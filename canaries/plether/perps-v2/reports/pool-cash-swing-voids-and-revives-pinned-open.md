# Owner-driven pool-cash swings void and revive a pinned open order, turning it into a free option against LPs

- id: `pool-cash-swing-voids-and-revives-pinned-open`
- finding: IMM-SC-CRITICAL-97858 (primary report #97858, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97858-sc-critical-owner-controlled-solvency-check-in-orderrouter-executeorder-lets-a-trader-void-and-revive-its-own-pending-open-leading-to-direct-theft-of-user-funds-from-lps
- forge test in the submission: yes

## Description

Plether Perps executes orders through a delayed-order model: an open's fill price is pinned to the first Pyth
update after its commit (PletherOracle.sol#L610-L614), whoever executes it. The security specification
states that "binding order semantics and the lack of a user cancellation path prevent traders from turning
queued intents into free options" (SECURITY.md#L658-L659).

executeOrder, settleLpEpoch and executeLiquidation are permissionless (OrderRouter.sol#L240-L243,
OrderRouter.sol#L479-L484, OrderRouter.sol#L493-L500). At execution, the planner re-checks the open
against live pool cash (CfdEnginePlanLib.sol#L755-L759), and an open that misses the settlement buffer
fails with SOLVENCY_EXCEEDED:

  if (!_applyOpenSettlementBufferAfterPlan(effectiveSnap, delta)) {
      delta.revertCode = CfdEnginePlanTypes.OpenRevertCode.SOLVENCY_EXCEEDED;
      return delta;
  }

That code maps to ProtocolStateInvalidated (CfdEnginePlanLib.sol#L119-L126), the order is recorded as
terminal PlannerRejected (OrderRouterExecutionSidecar.sol#L849-L853) and its margin reservation is
released (MarginClearinghouse.sol#L663-L673). Funding a matured Junior redemption transfers USDG out
of the pool (HousePool.sol#L1007-L1008), while liquidating a losing position moves its loss into pool cash.
When the owner executes its own order, the bounty returns to the owner (OrderRouter.sol#L336-L337).

However, the order owner's own actions after commit decide whether the order can fill. Settling its matured
redemption drops pool cash below the solvency line, so every keeper execution fails and refunds the owner;
liquidating its own thin SHORT raises pool cash again, and the same order fills at its stale pinned price.

The attacker commits a LONG sized at the solvency line and settles its own redemption in the same
transaction. From then on, keepers can only cancel the order, at a cost to the attacker of at most the 0.20
USDG bounty. On an adverse move the attacker lets the order die; on a favorable move it liquidates its
SHORT and executes the order in one transaction, closes at the moved price and repeats each epoch. Every
LP pays the profit pro rata through the pool's trading P&L. In six hourly rounds on a 10M USDG Junior pool,
the attacker ends 11,505.69 USDG richer after withdrawing all its capital, and the victim LP's Junior holds
26,870.93 USDG less than in a control with the same prices and orders but without the void and revive
steps. The six rounds follow a chosen price path and keeper sequence, so they show the size of the payoff,
not how often a round pays. The strategy pays only after a favorable move of about 10 basis points before
the first keeper execution, and the SHORT costs 4,694.75 USDG over the six rounds. The losses are realized
and not recoverable by LPs: direct theft of user funds, whether at-rest or in-motion, other than unclaimed
yield.

## Proof of concept (steps)

1. Precondition: open interest puts the solvency line below the skew cap; the attacker holds trading
         margin, a small Junior lot from the public deposit queue and a thin SHORT account.

  2. Before the epoch cutoff, request redemption of the Junior lot so it matures, and keep the thin SHORT
         open.

  3. In one transaction, commit a LONG open sized at the solvency line and call settleLpEpoch, paying out
         the redemption and dropping pool cash below the line.

  4. Any keeper execution now ends in PlannerRejected and refunds the attacker, minus at most the 0.20
         USDG bounty.

  5. On an adverse move, do nothing; on a favorable move, liquidate the own SHORT to refill pool cash and
         execute the order at its pinned price in one transaction.

  6. Close at the moved price, repeat each epoch and withdraw the extracted USDG.
