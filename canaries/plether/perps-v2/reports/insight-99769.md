# Repeated Pyth-fee check in OrderLiquidationBatchLogic inflates a sidecar near the contract-size limit

- id: `insight-99769`
- finding: IMM-SC-INSIGHT-99769 (primary report #99769, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99769-sc-insight-four-identical-pyth-fee-quote-and-require-blocks-in-orderliquidationbatchlogic-can-share-one-helper
- forge test in the submission: yes

## Description

The fee quote, msg.value check and PletherOracle__InsufficientFee revert at
OrderLiquidationBatchLogic.sol#L556-L559 are repeated verbatim in updateMarkPrice, executeLiquidation
and executeLiquidationBatch, each compiled separately into OrderRouterLiquidationBatchSidecar. The
copies waste permanent bytecode and deployment gas in a non-upgradeable contract measured at 24,546
bytes, about 30 bytes under the 24,576-byte EIP-170 limit, which constrains future fixes without putting
funds at risk.
