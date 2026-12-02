# StoredProtection field order wastes a storage slot and adds a fresh storage write per protection created

- id: `insight-99452`
- finding: IMM-SC-INSIGHT-99452 (primary report #99452, @Lion44261)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99452-sc-insight-positionprotectionbook-storedprotection-can-be-packed-into-11-slots-instead-of-12
- forge test in the submission: yes

## Description

The StoredProtection struct at PositionProtectionBook.sol#L137-L154 leaves triggerPublishTime,
triggeredLeg and status alone in a twelfth slot, while grouping them into the first two slots would fit it in
eleven. Because creation writes status, every protection pays an extra zero-to-nonzero storage write, about
21,890 gas in a storage-only harness rather than the deployed contract, with the trigger path and user
funds unaffected.
