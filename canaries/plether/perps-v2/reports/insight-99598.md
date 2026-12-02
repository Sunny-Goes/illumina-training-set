# Liquidation previews understate the account's retained settlement by the keeper share when the account liquidates itself

- id: `insight-99598`
- finding: IMM-SC-INSIGHT-99598 (primary report #99598, @tinnohofficial)
- severity: informational
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99598-sc-insight-liquidation-previews-understate-the-account-s-post-liquidation-settlement-by-the-keeper-share-when-the-account-liquidates-itself
- forge test in the submission: yes

## Description

Liquidation is permissionless and credits the keeper share to the caller, but the planner deducts the full
`liquidationChargeAssets` from `settlementRetainedAssets` and neither previewLiquidation nor
previewRouterLiquidation takes an executor, so a self-liquidating account ends above its preview.
Integrators and accounts will receive a projected balance understated by exactly the keeper share (90.11
versus 140.11 USDG on a 100,000 USDG position), breaking preview/live parity while the account loses no
value.
