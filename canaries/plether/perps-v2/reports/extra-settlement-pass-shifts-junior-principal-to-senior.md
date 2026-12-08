# Extra permissionless settlement pass over a value round trip shifts Junior principal to impaired Senior

- id: `extra-settlement-pass-shifts-junior-principal-to-senior`
- finding: IMM-SC-HIGH-99735 (primary report #99735, @ChaseTheLight)
- severity: high
- impact: Theft of unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99735-sc-high-an-extra-permissionless-settlement-pass-lets-senior-exit-with-housepool-junior-principal
- forge test in the submission: yes

## Description

Each HousePool reconciliation charges a shortfall to Junior first and then Senior without lowering the senior
high-water mark, and routes surplus first to restore Senior to that mark before Junior
(ACCOUNTING_SPEC.md#L331-L338). The tranche split should follow the pool's value, not the number of passes
that observe it.

distributeRevenue restores seniorPrincipal up to seniorHighWaterMark before crediting Junior
(HousePoolWaterfallAccountingLib.sol#L147-L158), while absorbLoss charges Junior first and never writes
the mark (HousePoolWaterfallAccountingLib.sol#L172-L183). planReconcile compares distributable value
with seniorPrincipal + juniorPrincipal as left by the previous pass
(HousePoolWaterfallAccountingLib.sol#L98-L110), and _reconcile writes the result unconditionally
(HousePool.sol#L1584). OrderRouter.settleLpEpoch has no caller check (OrderRouter.sol#L474-L484); it
installs the caller's Pyth mark and satisfies the pool's router-only branch
(OrderLiquidationBatchLogic.sol#L549-L581, HousePool.sol#L810-L815).

However, the two rules are not inverses. While Senior sits below its mark and Junior holds principal, a
roleless caller settles once when pool value is displaced and again after it returns: the upswing restores
Senior, the matching downswing is charged to Junior, and min(senior deficit, junior principal, swing)
moves from Junior to Senior with no net change in pool assets. A peak or a dip works, without price
manipulation. The armed state follows owner recapitalization and assignment of ownerless assets to Junior
(HousePool.sol#L698-L700).

Repeated over oscillations, this empties the Junior tranche (about 29,997 USDG in the reproduced scenario).
Junior redemptions price to zero while Senior redemptions pay at the inflated value; after an 80% Senior
exit, about 24,000 USDG is permanently lost to Junior. The loss reverses only if later revenue fills the whole
remaining senior deficit, and the junior ratio covenant caps per-pass Junior withdrawals (about 5,000
USDG), so Junior holders cannot exit first. The result is theft of unclaimed yield.
