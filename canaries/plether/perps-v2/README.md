# plether / perps-v2

Historical canary from the Plether Perps v2 Immunefi audit competition. **Status: uncertified
inventory** — the 63 deduplicated findings are recorded, but no bug carries a fix patch or a
reference PoC yet, so nothing here is counterfactually attributable or certified.

## 1. Sources

- Competition: https://immunefi.com/audit-competition/plether/information/ — 2026-11-02 to
  2026-11-16, finished; $80,000 pool; runnable PoC required at every severity.
- Competition repo: https://github.com/immunefi-team/audit-comp-plether at
  `a82d4fefb02768e5b3bddcc97dee371eee24fea8` (2026-10-29).
- Upstream: https://github.com/Plether-Fi/plether-core.
- Immunefi report (PDF, 136 pages, "Plether Audit Competition Report"):
  https://drive.google.com/file/d/1xmNgA5B6c9RORq_tgUP4UIqnTeGhtlIy/view
- Published submissions: https://reports.immunefi.com/plether (923 report pages).
- Scope: `packages/perps/src` minus six view-only contracts (`CfdEngineAccountLens`,
  `PerpsPublicLens`, `CfdClosePreview`, `SettlementMonitorLens`, `SettlementMonitorLensSidecar`,
  `CfdEngineOpenQuoter`) — 125 files, ~21,400 nSLOC.

## 2. Snapshot correspondence

The snapshot SHA `a82d4fef…` exists in the upstream repo under the same SHA (checked through the
GitHub API), so the competition repo is not a squashed copy. The blob-for-blob check from
AUTHORING §1 was not run.

## 3. Inventory + dedup

The dedup is Immunefi's, not ours. Their report states 310 researchers, 1,391 submissions, 917
confirmed reports, resolving into 63 unique findings plus 45 insights:

| severity | findings |
|---|---|
| critical | 18 |
| high | 10 |
| medium | 11 |
| low | 24 |
| **total** | **63** |
| insight | 45 |

Each finding is identified by one primary report (`IMM-SC-<SEVERITY>-<report id>`). Neither the
PDF nor the report pages publish which other confirmed reports are duplicates of which finding.

Files:

- `bugs.json` — the 63 findings, one row each.
- `insights.json` — the 45 insights, same row shape, `severity: "informational"`, no `win`.
  Not loaded by the lab; kept so a match on an insight is not scored as a false positive.
- `reports/<id>.md` — per finding: Immunefi's normalised description (and, for criticals, the
  PoC steps) extracted from the PDF, plus the link to the primary submission.

How each `bugs.json` field was derived:

- `id` — hand-written kebab slug of the mechanism.
- `notes` — the finding's title in Immunefi's report, verbatim.
- `severity`, `win` — the report's severity and its single named impact, mapped to the pack's
  `win_conditions.json` row. Three mediums carry an off-tier impact (two the low-tier row, one
  `direct-theft-of-user-funds`); recorded as published.
- `files` — every in-scope `.sol` file the report's description cites (53 findings). Where the
  description cites none (10 findings), the in-scope files cited at least twice on the primary
  submission's page. Paths are relative to `packages/perps/src`. Derived mechanically, not
  reviewed: they include context files as well as the root cause.
- `sites` — `File.sol#Lx-Ly` citations from the report's description (53 findings, 240 ranges,
  all within the files' length at the snapshot), `kind: "report-cited"`. These are cited lines,
  not fix-preimage hunks as AUTHORING §5 defines; `function` is empty.
- `source` — finding id, primary report id, researcher handle, submission URL.

## 4. Fix mapping

Not done. Upstream has 147 commits between the snapshot and 2026-11-27, 62 of them `fix(...)`.
Eight findings are named by id in a commit message:

| finding | commit | subject |
|---|---|---|
| 97600 | `a4a410e918` | fix(perps): keep refunded redemptions from masking funded claims |
| 97610 | `fef41d8f69` | fix(perps): preserve engine recovery ownership |
| 97893 | `898a32426e` | fix(perps): shift execution prices before applying the cap |
| 97971 | `fdabe2fd10` | fix(perps): defer self-trigger carry to the protected close |
| 98200 | `b2948cfcbe` | fix(perps): include committed carry before checking close bounds |
| 99663 | `57761d1c7c` | fix(perps): keep subminimum queued closes full-exit only |
| 97605 | `7c67d4cbda` | docs: accepted risk, no code fix |
| 99422 | `46dec7c010` | docs: accepted risk, no code fix |

The other 55 findings are unmapped.

## 5. Shortlist

None yet. AUTHORING asks for 3–5 function-isolated high/critical bugs per canary; this entry
records all 63.

## 6. Dropped candidates

None.

## 7. Certification results

None. Reference PoC material exists: the primary submission of 62 of the 63 findings contains a
forge test (all but low `withheld-execution-fee-unattributed-in-pool-custody`, #98727). None
has been extracted, ported or run.
