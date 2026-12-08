# Reference PoC — post-recapitalization-settlement-strands-recapitalization

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-MED-99501, primary report [#99501](https://reports.immunefi.com/plether/99501-sc-medium-a-temporary-favorable-mark-at-the-first-lp-settlement-after-a-recapitalization-strands-the-recapitalization-as-ownerless-value-and-leaves-senior-impaired) (@Cryptor).
- Test source: authored 2026-12-08 for this canary (the submission's forge test is not published). Harness idioms
  (impaired-Senior regime, owner `recapitalizePool`, exit-queue settle helpers, release configuration) follow the
  certified reference PoC for `recapitalization-lands-in-unassigned-assets` (#97968).
- Fix: snapshot-native port of upstream PR #180 (`61d2c195`, "exclude favorable unrealized marks from pre-recap loss
  recognition", merged 2026-12-07). The PR extends a pending-preview sidecar surface that does not exist at this
  snapshot, so the patch reimplements the same invariant in the snapshot's own reconcile path:
  `HousePoolReconcilePlanLib.planReconcile` computes a realized loss basis (raw distributable minus the positive
  terminal price delta and capped unassigned assets) whenever settleable recapitalization is pending and the
  terminal delta is positive; the mark-inclusive surplus above the post-loss principal is held back and routed as
  revenue by `HousePool._reconcile` only after the recapitalization is applied. The snapshot has no freshly-queued
  inflow tracking, so the realized basis strips only the favorable mark and capped unassigned assets. The patch
  touches 2 file(s) under `packages/perps/src`.

Mechanical notes: the test contract is named `PocTest` (the lab replays `forge test --match-contract PocTest`), tests
are prefixed `test_post_recapitalization_settlement_strands_recapitalization_`, and imports point at the in-tree
`target/perps/test/...` paths.

**Scenario mechanics.** The shock position is opened at mark `1e8` and settled at `1.01e8`, where the pool's
mark-to-close delta is negative (-2,000 USDG), so `absorbLoss` partially impairs Senior (gap ≈ 1,797.998603 USDG).
The owner recapitalizes the gap. The favorable settle installs `0.99e8`, where the terminal delta is positive
(+2,000 USDG ≥ gap): pre-fix, `distributeRevenue` closes the Senior gap with that marked value and the
recapitalization pass measures no gap, parking the whole amount in `unassignedAssets`. The second test reverses the
mark back to `1.01e8`: `absorbLoss` re-impairs Senior while the stranded amount stays ownerless. Delta signs were
measured on-chain through the public `TerminalNavBookV2.terminalLpPriceDeltaAssetAtoms` view.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_post_recapitalization_settlement_strands_recapitalization_FavorableMarkStrandsWholeRecapitalization`,
`test_post_recapitalization_settlement_strands_recapitalization_MarkReversalReimpairsSeniorWithValueStranded`.

## Mechanism

A temporary favorable mark at the first LP settlement after a recapitalization strands the recapitalization in
`unassignedAssets` and leaves Senior impaired. See `../../reports/post-recapitalization-settlement-strands-recapitalization.md`
for Immunefi's description.

## Verified counterfactual (2026-12-08)

Unpatched at the snapshot both tests pass: `unassignedAssets == 1797998603` (the whole recapitalization stranded),
and after the reversal Senior is re-impaired while the value stays ownerless. With
`fixes/post-recapitalization-settlement-strands-recapitalization.patch`: both tests fail —
`the whole recapitalization is stranded as ownerless value: 0 != 1797998603` — the recapitalization fills the
realized Senior gap and nothing is parked ownerless.
