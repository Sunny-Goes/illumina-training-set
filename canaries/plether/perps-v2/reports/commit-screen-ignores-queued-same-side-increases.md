# Commit screen ignores queued same-side increases, so an addMargin rescue turns a failing order into a free price option

- id: `commit-screen-ignores-queued-same-side-increases`
- finding: IMM-SC-CRITICAL-98854 (primary report #98854, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98854-sc-critical-missing-pending-order-check-in-cfdengine-addmargin-lets-a-trader-rescue-an-increase-that-fails-its-initial-margin-check-at-its-pinned-price-leading-to-direct-theft-of-user-funds-from
- forge test in the submission: yes

## Description

Plether's security model states that binding order semantics and the lack of a user cancellation path
"prevent traders from turning queued intents into free options" (SECURITY.md#L658-L659). Delayed orders fill
at the first Pyth update after their commit (PletherOracle.sol#L610-L614), and the planner classes
INSUFFICIENT_INITIAL_MARGIN as CommitTimeRejectable (CfdEnginePlanLib.sol#L82-L94): an open that will
miss its initial margin is meant to be rejected at commit, not left pending for the trader to decide on later.

The commit screen projects the account through its earlier queued orders with _queuedPosition, but uses
the projection only to reject opposing-side opens; the margin preview runs against the live position:

  // Project the live position through earlier account orders before checking the requested side.
  QueuedPositionView memory queuedPosition = _queuedPosition(host, engine, account);
  uint8 opposingCode = uint8(CfdEnginePlanTypes.OpenRevertCode.MUST_CLOSE_OPPOSING);
  if (queuedPosition.exists && queuedPosition.side != side) {
      revert OrderRouter__PredictableOpenInvalid(opposingCode);
  }

  uint64 commitMarkTime = engine.lastMarkTime();
  uint8 revertCode =
      host.engineLensForCommit().previewOpenRevertCode(account, side, sizeDelta, marginDelta,
  commitPrice);

At execution, queued orders fill in FIFO order and each open must pass the post-open initial-margin check
(CfdEnginePlanLib.sol#L431-L437); an open that fails it is recorded as terminal PlannerRejected
(OrderRouterExecutionSidecar.sol#L846-L853).

Two same-side increases committed together therefore both pass the screen against the same base-
margin excess, but at execution the first one spends that excess and the second fails, unless the owner
adds margin in between. CfdEngine.addMargin checks only the caller, a nonzero amount and an open
position (CfdEngine.sol#L505-L515); it never inspects pending orders. Because executeOrder has no caller
restriction (OrderRouter.sol#L240-L247), the owner can run the first order, top up margin and run the second
in one transaction, after the pinned price is already public.

One second before a scheduled release, an actor queues a small pre-order and a large increase margined
just above the commit-screen threshold. After the release it reads the direction from public market data. If
the pinned pre-release price favours the position, it performs the rescue and the large order fills at that
stale price; otherwise it does nothing and the large order dies for a small bounty. The large order becomes a
one-sided bet on the pinned price, paid by LPs, and the attack repeats at every scheduled release. On a fork
of the deployed v2.0.0 on Arbitrum Sepolia, one exercised run gives the actor 1,864.92 USDG and lowers
HousePool.totalAssets by 3,508.92 USDG against the no-attacker baseline, all borne by the Junior tranche,
with 1,644.00 USDG taken by the treasury as execution fees. The exercise transaction must land before the
deployment's executor runs the queued orders. The realised LP trading loss is not recoverable and is direct
theft of any user funds, whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. Holding a thin base position, the attacker commits two same-side increases one second before a
      scheduled release: a small pre-order and a large order margined to the commit-screen threshold plus
      a token amount, with no user execution bounds.

  2. Both orders pass the commit screen, since the stored mark is within the 60-second limit, and both pin
      to the first Pyth price published after the release.

  3. After the release, the attacker reads the price move from public market data to decide whether the
      pinned price favours its side.

  4. If it does, one transaction executes the pre-order, calls addMargin, then executes the large order,
      which now passes its initial-margin check and fills at the pre-release pinned price.

  5. If it does not, the attacker does nothing; the large order later fails at execution and is killed for the
      small bounty.

  6. The attacker closes the position on the next real tick and withdraws the profit drawn from the LP pool.
