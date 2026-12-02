# Redundant borrow-base sync in close-order commitment costs traders extra gas

- id: `insight-99454`
- finding: IMM-SC-INSIGHT-99454 (primary report #99454, @Psyone)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99454-sc-insight-repeated-borrow-base-sync-adds-gas-to-valid-close-commitments
- forge test in the submission: no

## Description

_realizeCarryFromSettlement already resyncs the borrow base whenever carry consumes margin, and
otherwise margin and maxProfitAssets are unchanged, yet reserveCloseOrderExecutionBounty still calls
`_syncPositionBorrowBase` unconditionally, rewriting an identical value provided the borrow base was in
sync on entry. Every trader committing a close pays roughly 3,077 extra gas for that write, a local test figure,
with no effect on funds or accounting.
