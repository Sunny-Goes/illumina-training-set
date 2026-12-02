# Reference PoC — assign-unassigned-assets-mints-junior-at-zero-mark

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-98209, primary report [#98209](https://reports.immunefi.com/plether/98209-sc-critical-assignunassignedassets-mints-junior-shares-at-zero-nav-while-the-old-shares-are-still-outstanding-so-one-receiver-takes-the-existing-junior-holders-recovery) (@Mclovin).
- Test source: https://gist.github.com/chj2934/82a9b336eebea9fbefe17d8d94e93a2d, extracted 2026-12-02.
- Fix: upstream PR #152, commit(s) `0b090de`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `AssignCaptureZeroNavTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_assign_unassigned_assets_mints_junior_at_zero_mark_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

The gist file holds two test contracts on one base. `AssignCaptureZeroNavTest` is the one renamed `PocTest` and replayed; `AssignCaptureRealisticRouteTest` is kept in the file but is not run by the lab.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_assign_unassigned_assets_mints_junior_at_zero_mark_GuardsRefuseTheStateAssignDoesNot`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_AssignAtZeroNav_ReceiverRedeemsOldHoldersRecovery`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_ExactGapRecapPlusTick_SameCapture`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_NoHarmlessOption`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_OwnerSelfAssignOneUsdg`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_P2_ExactGapRecap_UArisesBeforeNextSettlement`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_P1_RealisticRoute_CaptureAndAftermath`, `test_assign_unassigned_assets_mints_junior_at_zero_mark_P1_CapturedValueRedeemable`.

## Mechanism

assignUnassignedAssets mints new Junior shares to a single receiver at the current mark while Junior is marked at zero. See `../../reports/assign-unassigned-assets-mints-junior-at-zero-mark.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/assign-unassigned-assets-mints-junior-at-zero-mark.patch`:
four of the five tests fail (three with `TrancheVault__WithdrawalTooSmall()`, one at "minted the unguarded quote: 0 != …") — assignment at zero Junior value no longer mints shares; `…_NoHarmlessOption` passes on both legs.
