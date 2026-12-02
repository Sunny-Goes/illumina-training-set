# Queued increase in close admission lets a trader void its own committed close after the pinned price is published

- id: `queued-increase-voids-committed-close`
- finding: IMM-SC-CRITICAL-99280 (primary report #99280, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99280-sc-critical-close-admission-in-orderliquidationbatchlogic-counts-the-account-s-pending-increases-so-an-owner-can-cancel-its-own-committed-close-after-the-pinned-price-prints-leading-to-direct-th
- forge test in the submission: yes

## Description

Committed orders in Plether Perps are binding: "Users cannot cancel queued orders once committed"
(SECURITY.md#L366), and binding semantics "prevent traders from turning queued intents into free options"
(SECURITY.md#L658-L659). A delayed order fills at the first Pyth publication after its commit
(PletherOracle.sol#L610-L614), so a close committed before a scheduled release binds the trader to that
publication's price.

Close admission validates the requested size against _queuedPosition
(OrderLiquidationBatchLogic.sol#L344-L354), which starts from the live size and adds every pending same-
side increase:

  } else if (!queuedPosition.exists) {
      queuedPosition.exists = true;
      queuedPosition.side = pending.side;
      queuedPosition.size = pending.sizeDelta;
  } else if (pending.side == queuedPosition.side) {
      queuedPosition.size += pending.sizeDelta;
  }

At execution, the planner checks the close against the live position only and returns CLOSE_SIZE_EXCEEDS
when the close is larger (CfdEnginePlanLib.sol#L825-L828); that failure is recorded as terminal
PlannerRejected (OrderRouterExecutionSidecar.sol#L846-L853).

Nothing, however, ties the admitted close to the increase it relied on, and the owner decides whether that
increase fills after the price is published. An increase committed with zero marginDelta pays its fees from
free settlement or fails with MARGIN_DRAINED_BY_FEES (CfdEnginePlanLib.sol#L357-L364), an execution-time
code that the commit screen admits (CfdEnginePlanLib.sol#L100-L102,
OrderLiquidationBatchLogic.sol#L437-L446). With a position open, validateWithdraw checks position health
but not pending orders (CfdEngineSettlementSidecar.sol#L255-L285), and executeOrder has no caller
restriction (OrderRouter.sol#L240-L247).
One second before a scheduled release, an actor holding a large long commits a small close, a tiny zero-
margin increase, and a close sized to the rest of the position plus that increase, all pinned to the next
publication. After the price prints, it reads the direction from public trades. If the move favours the position,
it executes the small close itself and withdraws the settlement that close frees in the same transaction; the
increase then fails, the large close fails permanently, and the position rides the move. If the move is
unfavourable, the close fills at the pinned price. The actor gets the better of holding or closing for a bounty
of about 0.11 USDG, and LPs pay the difference. In the demonstration, the Junior LP ends 33,075.93 USDG
below the scenario where the close binds, and the actor withdraws 10,709.71 USDG more than it deposited.
The actor must execute and withdraw before a keeper runs the queued increase. Losses are realised on
settlement, repeat at every scheduled release, and are direct theft of any user funds, whether at-rest or in-
motion, other than unclaimed yield.

## Proof of concept (steps)

1. The attacker holds a large long (263,124 lots, about 25.34M USDG notional, 250,000 USDG margin)
      and keeps only the increase's bounty as free settlement.

  2. One second before a scheduled release, it commits in one transaction C0 (close 24 lots), I0 (increase
      11 lots, zero margin) and C1 (close live − 24 + 11 lots), all pinned to the next Pyth publication.

  3. C1 passes admission only because I0 is counted in the queued projection; without I0 it reverts
      OrderRouter__SizeExceedsQueued.

  4. The release prints, and the attacker reads the direction from public trades about two seconds later.

  5. On a favourable move, the attacker calls executeOrder(C0) itself and withdraws the roughly 18.67
      USDG of free settlement C0 released, in one transaction.

  6. The keeper then runs I0, which fails MARGIN_DRAINED_BY_FEES, and C1, which fails CLOSE_SIZE_EXCEEDS;
      both failures are terminal.

  7. The attacker keeps the position through the move and closes later at the post-release price, with the
      profit paid by HousePool.
