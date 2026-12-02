# Pending trading revenue is booked gross of trader payouts, letting Junior LPs withdraw the ownerless unassignedAssets reserve

- id: `pending-revenue-booked-gross-of-trader-payouts`
- finding: IMM-SC-CRITICAL-99855 (primary report #99855, @n0fr33w1f14u)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99855-sc-critical-gross-pending-trading-revenue-is-never-netted-against-trader-payouts-letting-junior-lps-withdraw-quarantined-unassignedassets
- forge test in the submission: yes

## Description

Owner recapitalization of HousePool restores Senior principal to its high-water mark and leaves any excess
in unassignedAssets, an ownerless reserve. The project's architecture map states that unassigned assets
"Require explicit assignment; cannot silently become windfall LP ownership"
(INTERNAL_ARCHITECTURE_MAP.md#L75).

While seniorPrincipal + juniorPrincipal == 0, recordClaimantInflow adds every revenue receipt in full to
pendingTradingRevenueAssets (HousePool.sol#L624-L651). payOut only lowers accountedAssets and transfers
tokens (HousePool.sol#L604-L613); the bucket shrinks only when reconciliation settles it
(HousePool.sol#L1787-L1792). planReconcile deducts the whole bucket from distributable and then caps
unassignedAssets to the remainder (HousePoolReconcilePlanLib.sol#L68-L74):

  if (pendingBucketAssets > 0) {
      snapshot.distributable =
          snapshot.distributable > pendingBucketAssets ? snapshot.distributable -
  pendingBucketAssets : 0;
  }

  plan.state.unassignedAssets =
      state.unassignedAssets > snapshot.distributable ? snapshot.distributable :
  state.unassignedAssets;

The bucket itself is capped only against total distributable NAV (HousePool.sol#L1829-L1834), and
applyRevenueIntent credits it to Senior up to the high-water mark, then to Junior
(HousePoolPendingPreviewLib.sol#L158-L188).

However, the bucket holds gross receipts while pool cash holds receipts minus payouts. With reserve U,
bucket R and payouts X, reconciliation leaves the reserve at U − X and gives the tranches R, instead of U and
R − X, and the shortfall is never recorded or restored.
Once both principals are wiped while a large reserve exists and Junior share supply survives, an attacker
holding Junior shares runs offsetting LONG and SHORT pairs: each losing leg inflates pending revenue,
each winning leg is paid from pool cash, and pool cash barely moves. A permissionless settleLpEpoch then
turns the reserve into withdrawable Junior principal, which the attacker redeems. In the PoC, the owner's
documented recapitalizePool() into a small pool parks 980k USDG in unassignedAssets. Ten hedged 300k
round trips raise pending revenue to 161,039 USDG while cash rises only 6,967 USDG, and settlement writes
the reserve down by 154,071 USDG, credits 151,038 USDG to Junior and pays the attacker 75,519 USDG on a
5,000 USDG deposit, at a trading cost of about 9,311 USDG. No code path restores the reserve, and a later
assignUnassignedAssets() can only assign the reduced balance. The loss grows with the cycles completed
before settlement, up to the full unassignedAssets balance: direct theft of user funds, whether at-rest or in-
motion, other than unclaimed yield.

## Proof of concept (steps)

1. The owner calls recapitalizePool(), and the 980k USDG surplus is parked in unassignedAssets.

  2. A realized 6% trader gain on a 400k LONG exceeds the ~20k of LP principal, and a settlement
      persists both principals at zero while Junior share supply survives.

  3. Hedge traders open equal 300k LONG and SHORT positions and close both after a 5% move, ten
      times with no LP settlement in between.

  4. Each losing leg adds to pending revenue, which reaches 161,039 USDG, while winning legs are paid
      from pool cash, which rises only 6,967 USDG.

  5. The attacker requests redemption of its pre-existing Junior shares and, one epoch later, anyone calls
      OrderRouter.settleLpEpoch().

  6. Reconciliation writes unassignedAssets down by 154,071 USDG, credits 151,038 USDG to Junior and
      funds the attacker's 75,519 USDG redemption.
