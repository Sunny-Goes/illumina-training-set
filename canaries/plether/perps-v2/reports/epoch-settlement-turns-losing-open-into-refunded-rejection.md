# LP epoch settlement before execution turns a losing committed open into a refunded SOLVENCY_EXCEEDED rejection

- id: `epoch-settlement-turns-losing-open-into-refunded-rejection`
- finding: IMM-SC-LOW-98039 (primary report #98039, @abarbatei)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98039-sc-low-committed-open-orders-can-be-cancelled-at-no-cost-after-their-fill-price-is-known-because-any-caller-can-shrink-housepool-depth-through-orderrouter-settlelpepoch-incomplete-fix-of-sc-m4-c
- forge test in the submission: yes

## Description

The open planner returns SOLVENCY_EXCEEDED when pool depth no longer supports an open (L421-L424, L448-
L452), and at execution that code is classified as `ProtocolStateInvalidated`, a terminal rejection whose
cleanup in `settleOrderFromSidecar` releases the committed order margin. However, depth is not fixed
between commitment and execution: the permissionless `settleLpEpoch` funds matured LP redemptions
(`_settleLpEpoch`) and lowers vault depth. When the price moves too far against a committed open, settling
an epoch before execution makes the losing order fail with SOLVENCY_EXCEEDED and returns its full margin,
while a favourable order executes normally. The trader holds a free option on committed opens: the contract
fails to deliver promised returns, but doesn't lose value.
