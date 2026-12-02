# Unreachable senior-coupon checkpoint in initializeSeedPosition wastes 127 bytes of HousePool runtime code

- id: `insight-98540`
- finding: IMM-SC-INSIGHT-98540 (primary report #98540, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98540-sc-insight-remove-the-always-no-op-senior-coupon-checkpoint-helper-to-recover-127-housepool-runtime-bytes
- forge test in the submission: no

## Description

In initializeSeedPosition, `_reconcile` runs first and brings lastSeniorCouponCheckpointTime up to
block.timestamp, and nothing before _checkpointSeniorCouponBeforePrincipalMutation can move it back,
so the helper always sees zero elapsed time and returns before any of its accounting branches. The helper
and its only call are dead code costing 127 runtime bytes, which leaves HousePool 5 bytes below the 24,576-
byte EIP-170 limit and constrains room for future changes.
