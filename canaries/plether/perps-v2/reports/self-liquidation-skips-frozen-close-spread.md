# Self-liquidation lets a liquidatable trader skip the frozen-close spread and execution fee and keep the keeper share

- id: `self-liquidation-skips-frozen-close-spread`
- finding: IMM-SC-MED-97649 (primary report #97649, @Magnum)
- severity: medium
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97649-sc-medium-missing-keeper-account-check-plus-under-priced-liquidation-lets-a-trader-liquidate-their-own-position-as-a-fee-free-exit-bypassing-the-50-bps-frozen-close-spread-the-4-bps-execution-fe
- forge test in the submission: yes

## Description

A voluntary close pays an execution fee and, while the oracle is frozen, an LP-owned frozen-close spread,
both fed into the close economics by `_buildCloseState`. Liquidation follows a separate schedule:
`planLiquidation` prices the exit at the account-adverse liquidation price and assesses the liquidation
charge, but neither the spread nor the execution fee. The permissionless `executeLiquidation` passes
msg.sender as the keeper, and the clearinghouse credits the keeper share of the charge to that address.

However, nothing checks that the keeper differs from the liquidated account: in `_applyLiquidation`,
keeper != delta.account only gates curve synchronization and checkpointing. Once a position is
liquidatable, for example during a weekend frozen window, the trader can liquidate it instead of
committing a close, so the exit skips the frozen-close spread and the execution fee, and the keeper share
returns to the trader's own account. A second address yields the same economics, so the missing check
only removes the need for one. The protocol forgoes the spread and fee a voluntary exit would have paid:
the contract fails to deliver promised returns, but doesn't lose value.
