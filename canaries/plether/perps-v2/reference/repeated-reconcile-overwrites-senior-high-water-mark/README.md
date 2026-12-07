# Reference PoC — repeated-reconcile-overwrites-senior-high-water-mark

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97844, primary report [#97844](https://reports.immunefi.com/plether/97844-sc-high-repeated-capped-recapitalization-erases-senior-s-recovery-watermark) (@TaiChi_Audit_Group).
- Test source: inline in the report (`THCappedRecap.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #139, commit(s) `a29c43d` (squash); the patch is its first pre-squash commit `44cc134`; the patch touches 4 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `CappedRecapWatermarkPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_repeated_reconcile_overwrites_senior_high_water_mark_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

**Shared patch.** Upstream fixed this finding together with two other certified highs (`stale-recapitalization-residual-reverts-settle-epoch` #97760, `repeated-reconcile-overwrites-senior-high-water-mark` #97844, `recapitalization-lands-in-unassigned-assets` #97968) in one refactor that replaces the reconcile planning library. The three bugs carry the same patch file, so the counterfactual judge cannot tell them apart. The PR's second pre-squash commit (`3137029`, payout-debit bookkeeping) is not needed to kill any of the three exploits and is left out.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_repeated_reconcile_overwrites_senior_high_water_mark_PoC_RepeatedRecapSettlementStealsSeniorRecovery`.

## Mechanism

Repeated reconcile after a partial recapitalization overwrites the senior high-water mark and diverts Senior recovery to Junior. See `../../reports/repeated-reconcile-overwrites-senior-high-water-mark.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/repeated-reconcile-overwrites-senior-high-water-mark.patch`:
the test fails its final balance assertion (`101002776271 !~= 195839198794`) — the senior high-water mark survives the repeated reconcile and Junior does not receive Senior's recovery.
