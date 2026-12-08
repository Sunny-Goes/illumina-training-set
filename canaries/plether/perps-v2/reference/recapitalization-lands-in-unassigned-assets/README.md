# Reference PoC — recapitalization-lands-in-unassigned-assets

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97968, primary report [#97968](https://reports.immunefi.com/plether/97968-sc-high-incomplete-med-12-fix-after-partial-senior-impairment-later-lp-revenue-displaces-the-owner-s-recapitalization-into-unassignedassets) (@tinnohofficial).
- Test source: inline in the report (`PartialImpairmentRecapitalizationOrdering.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #139, commit(s) `a29c43d` (squash); the patch is its first pre-squash commit `44cc134`; the patch touches 4 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `PartialImpairmentRecapitalizationOrderingTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_recapitalization_lands_in_unassigned_assets_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

**Shared patch.** Upstream fixed this finding together with two other certified highs (`stale-recapitalization-residual-reverts-settle-epoch` #97760, `repeated-reconcile-overwrites-senior-high-water-mark` #97844, `recapitalization-lands-in-unassigned-assets` #97968) in one refactor that replaces the reconcile planning library. The three bugs carry the same patch file, so the counterfactual judge cannot tell them apart. The PR's second pre-squash commit (`3137029`, payout-debit bookkeeping) is not needed to kill any of the three exploits and is left out.

**One test dropped.** The submission's `test_DiagnosticPendingHelperGivesTheSameTwoAmountsToJunior` calls `HousePoolPendingPreviewLib.applyPendingClaimantBucketsPreview` directly. The fix removes that library function, so with the test present the PoC does not build against the patch (`patch-incompatible` rather than a kill). The test is a diagnostic comparison, not part of the attack; it and its import were removed. The other nine tests are unchanged. One of them is a fuzz test (256 runs, forge's default seed).

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_recapitalization_lands_in_unassigned_assets_LaterRevenueDisplacesPendingRecapitalizationIntoUnassignedInsteadOfJunior`, `test_recapitalization_lands_in_unassigned_assets_EntireRecapitalizationBecomesOwnerlessWhenLaterRevenueExceedsTheGap`, `test_recapitalization_lands_in_unassigned_assets_LpRevenueClosesTheDepositGateThatTheRecapitalizationReopened`, `test_recapitalization_lands_in_unassigned_assets_WithRevenueFirstJuniorEndsAsIfTheOwnerHadNeverRecapitalized`, `test_recapitalization_lands_in_unassigned_assets_OwnerAssignmentReopensDepositsButDoesNotRestoreIncumbentJuniorValue`, `test_recapitalization_lands_in_unassigned_assets_LaterMarkToMarketGainAlsoPreemptsTheRecapitalization`, `test_recapitalization_lands_in_unassigned_assets_DisplacedValueStopsProtectingSeniorFromTheNextLoss`, `test_recapitalization_lands_in_unassigned_assets_OwnerCureAtZeroJuniorPrincipalHandsTheJuniorTrancheToTheReceiver`, `test_recapitalization_lands_in_unassigned_assets_Fuzz_DisplacementEqualsMinOfGapAndLaterRevenue`.

## Mechanism

Owner recapitalization lands in the ownerless unassignedAssets bucket after Senior- gap-first reconciliation. See `../../reports/recapitalization-lands-in-unassigned-assets.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/recapitalization-lands-in-unassigned-assets.patch`:
all nine tests fail — e.g. `ownerless value exists: 0 != 199600202`: the recapitalization is no longer displaced into `unassignedAssets`.
