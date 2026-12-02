# assignUnassignedAssets mints new Junior shares to a single receiver at the current mark while Junior is marked at zero

- id: `assign-unassigned-assets-mints-junior-at-zero-mark`
- finding: IMM-SC-CRITICAL-98209 (primary report #98209, @Mclovin)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98209-sc-critical-assignunassignedassets-mints-junior-shares-at-zero-nav-while-the-old-shares-are-still-outstanding-so-one-receiver-takes-the-existing-junior-holders-recovery
- forge test in the submission: yes

## Description

`assignUnassignedAssets` is the owner's path for moving ownerless pool value into a tranche. Its NatSpec
sets the rule: it bootstraps quarantined LP assets "by minting matching shares" and "prevents later LPs
from implicitly capturing previously ownerless value".

The function reconciles, quotes shares for the whole unassignedAssets balance, adds that balance to the
selected tranche's principal and mints the quoted shares to one receiver. For Junior,
`quoteBootstrapDeposit` prices the assignment against Junior's principal at the current mark, read through
`_depositPricingAssets` from `getPendingDepositTrancheState`, and `_convertToSharesUsingAssets`
returns Math.mulDiv(assets, accruedTotalSupply() + VIRTUAL_SHARES, totalAssets_ + 1, rounding), with
`VIRTUAL_SHARES` set to 1,000.

However, the function accepts an assignment to Junior while Junior is marked at zero, and the quote then
prices against nothing. With totalAssets_ at zero the divisor is 1, so the single receiver gets assets ×
(accruedTotalSupply() + 1000) shares: more than the entire existing Junior supply for any non-zero
amount.

The existing Junior shares, worth zero at the mark at that moment, keep their count while the receiver's
new shares outnumber all of them combined, so one address chosen in an owner action ends up holding
most of the tranche. The result is direct theft of any user funds, whether at-rest or in-motion, other than
unclaimed yield.
