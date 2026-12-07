# plether / v2 — curation record (in progress)

**Type:** historical canary (audit-competition-derived), from the Plether Perps Immunefi audit
competition (2026-11-02 → 2026-11-16). Second historical canary in the store, after
`vechain-stargate/hayabusa`.

Status: **catalogue stage**. `bugs.json` carries all 63 unique findings from the official
competition report as catalogued rows (no `fix`/`reference_poc` yet); certification proceeds in
waves per the plan below. This README becomes the full §8-format curation record when the waves
complete.

## Sources

- **Competition**: [Audit Competition | Plether](https://immunefi.com/audit-competition/plether/) —
  $80k pool, 310 researchers, 1,391 submissions, 917 confirmed reports, 63 unique findings
  (18 critical, 10 high, 11 medium, 24 low, plus 45 insights). Scope ~21,400 nSLOC.
- **Pin**: [immunefi-team/audit-comp-plether](https://github.com/immunefi-team/audit-comp-plether),
  tip `a82d4fefb02768e5b3bddcc97dee371eee24fea8` (2026-10-29) — competition snapshot.
- **Ground truth**: [Past-Audit-Competitions/plether](https://github.com/immunefi-team/Past-Audit-Competitions/tree/main/plether)
  (924 published reports) and the official deduped report, `audits/plether-immunefi-audit-competition-report-2026-11-16.pdf`
  in the upstream repo (the findings index and write-ups used for this catalogue).
- **Upstream repo (fix history)**: [Plether-Fi/plether-core](https://github.com/Plether-Fi/plether-core) —
  the competition repo is its fork; the snapshot SHA resolves upstream, and the post-competition
  fix wave (2026-11-19 → 2026-11-26, mostly one PR per finding) is where fixes are identified (D23).

## Snapshot correspondence

`a82d4fef…` exists in upstream `Plether-Fi/plether-core` (the fork mirrors upstream at competition
launch). The blob-for-blob correspondence check over `packages/perps` (AUTHORING §1) is pending —
recorded here when run.

## Catalogue notes

- All 63 findings from the official report's findings index, in severity order.
- `win` is the finding's official impact class, mapped onto the pack's win rows.
- `files`/`sites` are report-derived (the finding's asset plus cited `file.sol#Lx-y` locations) and
  are refined per bug from the fix preimage during certification (AUTHORING §5).
- Accepted-risk findings (no fix will exist — e.g. M-97605, M-99422, the accepted VPI-collection
  risk) stay without `fix` permanently: detection-level ground truth only.

## Certification plan (waves)

1. Breadth skeleton (5): `CRITICAL-97591` (VPI-refund NAV), `CRITICAL-99075/98172` (supply
   overflow freeze), `CRITICAL-98014` (oracle watermarks), `CRITICAL-99536/99280` (free-option
   order voiding), `HIGH-97592` (permissionless protection retry) — one per mechanism family.
2. Remaining criticals and highs in theme batches (NAV composition, free-option orders,
   overflow/unassigned, oracle, waterfall).
3. Mediums, then lows; accepted-risk rows documented but never fix-carrying.

Entangled fixes merge per D23/AUTHORING §4; every certified bug passes `ci/certify.sh` and the
full specificity matrix before the wave closes.

## Certification results

Pending — recorded here per wave.
