# Trader-set executionWindowSeconds below keeper latency lets the owner fill pinned orders only on favourable moves

- id: `execution-window-below-keeper-latency`
- finding: IMM-SC-CRITICAL-99136 (primary report #99136, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99136-sc-critical-missing-minimum-execution-window-in-the-orderrouter-commit-check-turns-every-pinned-order-into-a-free-option-and-leads-to-direct-theft-of-lp-funds
- forge test in the submission: yes

## Description

A committed order fills at the first Pyth update published at or after its commit time plus one second,
regardless of who executes it (PletherOracle.sol#L610-L614). The security specification states that "binding
order semantics and the lack of a user cancellation path prevent traders from turning queued intents into
free options" (SECURITY.md#L658-L659).

Each order carries a trader-chosen executionWindowSeconds. Commit validation rejects it only when it is zero
or above maxExecutionWindowSeconds:

  if (bounds.executionWindowSeconds == 0 || bounds.executionWindowSeconds >
  host.maxExecutionWindowSeconds()) {
      revert OrderRouter__InvalidExecutionWindow();
  }

That maximum defaults to 60 seconds (OrderExecutionOrchestrator.sol#L11), and the admin check bounds
only the maximum (OrderRouterAdmin.sol#L338-L343). The lifecycle book stores the deadline as commit
time plus the window (OrderLifecycleBook.sol#L287-L295). executeOrder is open to any caller
(OrderRouter.sol#L240-L243). Past the deadline, the order settles as Expired before any oracle work
(OrderRouterExecutionSidecar.sol#L388-L394), its full committed margin is released (OrderRouter.sol#L303)
and the bounty returns to the account when the account is the executor (OrderRouter.sol#L336-L337).

However, no floor ties the window to keeper latency or to the 15-second orderSettlementWindow
(PletherOracle.sol#L87). A 2–3 second window expires before a keeper that takes 4–7 seconds to reach
the order in deployment data, while the pinned price is already public, so the owner sees the direction of the
move and alone decides whether the order fills.

The attacker commits a maximum-size LONG and a maximum-size SHORT in one block, with 2-second and
3-second windows, which guarantees one winning leg. The owner executes the favoured leg at the stale
pin, the other leg lapses as Expired with its full margin back, and the winner is closed at the moved price
with the profit paid from LP capital. Six 30 bp rounds on a 10M USDG pool net the attacker 50,065.40
USDG and cut the victim LP's Junior by 59,632.68 USDG. Replaying the real 6 November payrolls move of
−13.04 bp gives the attacker 1,592.72 USDG and costs LPs 3,191.04 USDG. The take scales with pool depth
and release frequency and repeats without limit. The attack relies on the move's direction being readable by
the deadline, which the 6 November data puts at about 1.3 seconds after commit. The losses are realized
PnL payouts with no recovery path: direct theft of user funds, whether at-rest or in-motion, other than
unclaimed yield.

## Proof of concept (steps)

1. Fund two plain contract accounts with 400,000 USDG each in the clearinghouse.

  2. Before a release, commit a maximum-size LONG and SHORT (about 3.99M USDG notional, 200,000
      USDG margin each) in one block, with 2 s and 3 s windows.

  3. Both orders pin to the Pyth update at commit + 1, and the market then moves.

  4. At its deadline, the owner executes the leg the move favours with the pinned update, filling it at the
      stale price.

  5. The losing leg passes its deadline before the keeper arrives and settles as Expired, returning its full
      margin.

  6. Close the winner at the moved price, with the pool paying the profit from LP capital; repeat and
      withdraw.
