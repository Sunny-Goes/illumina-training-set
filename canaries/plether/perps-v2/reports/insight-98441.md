# Unused onlyVault reconcile() wrapper occupies scarce EIP-170 headroom in HousePool

- id: `insight-98441`
- finding: IMM-SC-INSIGHT-98441 (primary report #98441, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98441-sc-insight-remove-the-unreachable-housepool-reconciliation-entrypoint-to-recover-100-runtime-bytes
- forge test in the submission: no

## Description

While the internal _reconcile is reached directly from finalizePoolConfig, assignUnassignedAssets,
initializeSeedPosition and _settleLpEpoch, the external onlyVault `reconcile()` wrapper has no caller
anywhere in packages/perps/src, yet remains a deployed, authorized selector. The wrapper accounts for 100
runtime bytes in a contract measured only 5 bytes under the 24,576-byte EIP-170 limit, which could block a
future upgrade and widens the audit and integration surface; no funds are at risk.
