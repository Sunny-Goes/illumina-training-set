# Full-balance redemption exemption is checked after a fallible pool pricing call in TrancheVault

- id: `insight-100049`
- finding: IMM-SC-INSIGHT-100049 (primary report #100049, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/100049-sc-insight-full-balance-redemption-exemption-is-checked-after-not-before-a-fallible-pool-pricing-view
- forge test in the submission: no

## Description

A full-balance redemption is exempt from the minimum-size rule, but `_requireMinimumRedeemSize`
evaluates estimateRedeemAssets(shares), which prices the shares through
HousePool.getPendingTrancheState and lens snapshot views, before the local shares < maxShares
exemption, so a revert in that chain also reverts an exempt request. While those views revert, LPs cannot
queue full-balance redemptions, which succeed once pricing recovers, and every full-balance request pays
gas for pricing it never needs.
