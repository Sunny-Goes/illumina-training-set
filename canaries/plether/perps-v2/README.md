# plether / perps-v2

Historical canary from the Plether Perps v2 Immunefi audit competition. **Status: 1 of 63
findings certified** (`partial-close-netting-strips-residual-margin`, critical). The other 62 are
recorded without a fix patch or reference PoC, so they are not counterfactually attributable.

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

Exact, checked 2026-12-02. The competition repo's HEAD is the upstream commit itself
(`a82d4fef…`, same SHA, same root tree `d88b5f9f…`), so it is not a squashed copy. The AUTHORING §1
blob-for-blob loop over `packages/perps/src` (131 files) reports zero differences. `<CORR>` =
`a82d4fefb02768e5b3bddcc97dee371eee24fea8`.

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
- `sites` — for certified bugs, the fix patch's preimage hunks (AUTHORING §5). For the rest:
  `File.sol#Lx-Ly` citations from the report's description (53 findings, 240 ranges,
  all within the files' length at the snapshot), `kind: "report-cited"`. These are cited lines,
  not fix-preimage hunks as AUTHORING §5 defines; `function` is empty.
- `source` — finding id, primary report id, researcher handle, submission URL.

## 4. Fix mapping

Done at the commit level on 2026-12-02 against upstream `master` at `35d8ae3` (2026-11-27, the
v2.1.0 Arbitrum Sepolia testnet release). No patch has been extracted and no mapping has been
tested: every row below comes from reading, and AUTHORING §4 says certification, not reading,
decides sufficiency.

Method:

- **named** — the finding's primary report id appears in the PR's "Related Immunefi reports"
  section, the PR body, or the commit message. This covers 46 findings.
- **content** — no id anywhere; matched by the commit's subject and diff against the report's
  mechanism and cited lines (10 findings).
- Each mapping was cross-checked by mapping every post-snapshot commit's changed lines back to
  snapshot coordinates and intersecting them with the finding's `sites`.

| status | critical | high | medium | low | total |
|---|---|---|---|---|---|
| fixed | 14 | 8 | 5 | 15 | 42 |
| partial | 1 | 0 | 1 | 0 | 2 |
| mitigation | 2 | 1 | 0 | 0 | 3 |
| unclear | 0 | 1 | 2 | 2 | 5 |
| accepted | 0 | 0 | 3 | 0 | 3 |
| open PR | 1 | 0 | 0 | 0 | 1 |
| none found | 0 | 0 | 0 | 7 | 7 |

Status meanings: *fixed* — a merged code change the upstream PR presents as the fix; *partial* —
the PR says it covers part of the report; *mitigation* — the PR calls itself a mitigation, or the
change is off by default or outside the in-scope contracts; *unclear* — candidate commits exist but
the link is not established; *accepted* — documented as accepted risk, no code change; *open PR* —
a fix exists only in an unmerged PR; *none found* — the cited code is unchanged at upstream HEAD
and no commit, PR or `SECURITY.md` entry refers to the finding.

Things that follow from this:

- **Not every finding is fixed upstream.** Report 97677 (critical) is fixed only in open PR #175,
  seven lows have no fix at all, and three findings are accepted risks. Check these against the
  disclosure rule before publishing a patch or PoC for them.
- **The "62 `fix(...)` commits" count is unrelated to the 63 findings.** It counts every commit
  whose subject starts with `fix`, including CI, test, keeper, paymaster and build fixups. The
  mapping is many-to-many: squash commit `a29c43d` (PR #139) carries five findings, PR #143 three,
  and several findings need more than one commit.
- **Entanglement is heavy.** PR #139 and PR #140 are multi-finding changes, `628ad5c` bumps every
  pragma to 0.8.39, and `7843995` is an integration fixup touching many of the same files. Per-bug
  patches will be hunk subsets (AUTHORING §4).
- Commits `2897797`, `197f30c` and `5633582` (PR #140) are dated 2026-11-12 and 2026-11-16, inside
  the competition window; they merged on 2026-11-22.
- Commits listed per PR are the ones touching `packages/perps/src`; test-only commits are omitted.
  PRs #140–#169 merged to `master` on 2026-11-22; the "#171 (direct)" commits were made on the
  integration branch merged as PR #171 on 2026-11-27.

| report | severity | bug id | status | PR | commits | basis | note |
|---|---|---|---|---|---|---|---|
| 97591 | critical | `junior-nav-ignores-open-vpi-accrued` | fixed | #140 | `2897797` `197f30c` `5633582` `58b2ce5` | named |  |
| 97677 | critical | `junior-redemption-against-uncollected-pnl-pledge` | open PR | #175 (open) | — | named | not merged at upstream HEAD; the bug is still present on `master` |
| 97858 | critical | `pool-cash-swing-voids-and-revives-pinned-open` | fixed | #157 | `07f1bb7` `c57707e` `1e473c6` `d1013bc` | named | PR says it addresses the LP-withdrawal path |
| 97906 | critical | `stale-post-commit-pyth-tick-at-macro-release` | mitigation | #154 | `17590e0` | named | adds a configurable settlement delay; ships with the old one-second default, so default behaviour is unchanged |
| 98014 | critical | `oracle-rotation-drops-feed-timestamp-watermarks` | fixed | #153 | `1e0cffe` `3281dab` | named |  |
| 98035 | critical | `open-vpi-rebate-no-lifetime-floor` | partial | #140 | `2897797` `197f30c` `5633582` `58b2ce5` | named | PR covers the share-pricing part of the report only |
| 98172 | critical | `junior-share-supply-overflow-freezes-redemptions` | fixed | #143 | `d4dd7cf` | named |  |
| 98209 | critical | `assign-unassigned-assets-mints-junior-at-zero-mark` | fixed | #152 | `0b090de` | named |  |
| 98854 | critical | `commit-screen-ignores-queued-same-side-increases` | fixed | #155 | `489730b` `e11df30` `1021d3b` | named | open PR #176 is a follow-up for partial closes |
| 98941 | critical | `liquidation-cleanup-cancels-price-pinned-open` | fixed | #151 | `806ff63` `81837db` `e89b33d` | named |  |
| 99075 | critical | `junior-fee-accrual-overflow-blocks-epoch-settlement` | fixed | #143 | `c05cff3` | named |  |
| 99136 | critical | `execution-window-below-keeper-latency` | fixed | #148 | `199d20d` | named |  |
| 99280 | critical | `queued-increase-voids-committed-close` | fixed | #163 | `3e52aba` `2834705` | named |  |
| 99536 | critical | `queued-open-fill-or-void-after-price-public` | fixed | #150 | `316da79` | named |  |
| 99589 | critical | `committed-opens-add-no-lp-liability` | mitigation | #156 | `2c65838` | named | keeper script only (`script/`, out of scope); PR says the contract-level valuation remains a separate issue |
| 99756 | critical | `zero-value-senior-head-defers-junior-exit` | fixed | #149 | `45030e7` | named |  |
| 99855 | critical | `pending-revenue-booked-gross-of-trader-payouts` | fixed | #144 | `9c4bdce` | named |  |
| 100087 | critical | `partial-close-netting-strips-residual-margin` | fixed | #147 | `b1693a4` | named |  |
| 97590 | high | `hedged-pair-close-latches-degraded-mode` | mitigation | #138, #139 | `d0fcf1d` `a29c43d` | named | both PRs label themselves mitigations; the degraded-mode trigger is not changed |
| 97592 | high | `permissionless-protection-retry-consumes-latched-state` | fixed | #158 | `53ce1dc` | named |  |
| 97628 | high | `junior-deposit-quote-overflow-halts-lp-settlement` | fixed | #143 | `d4dd7cf` | named | PR #159 for the same report was closed unmerged |
| 97760 | high | `stale-recapitalization-residual-reverts-settle-epoch` | fixed | #139 | `a29c43d` | named | squash commit shared by five findings |
| 97844 | high | `repeated-reconcile-overwrites-senior-high-water-mark` | fixed | #139 | `a29c43d` | named | squash commit shared by five findings |
| 97881 | high | `frozen-window-senior-exit-strands-fee-principal` | fixed | #161 | `9ce3cc4` | named |  |
| 97903 | high | `unbounded-close-vpi-charge-at-small-pool-depth` | fixed | #162 | `fc45af4` | named |  |
| 97968 | high | `recapitalization-lands-in-unassigned-assets` | fixed | #139 | `a29c43d` | named | squash commit shared by five findings |
| 98416 | high | `back-to-back-override-days-freeze-oracle` | unclear | #146 | `75c48bc` `f00c109` | named | PR lists it as "remains related"; the weekend lockout "still needs to be checked" |
| 99735 | high | `extra-settlement-pass-shifts-junior-principal-to-senior` | fixed | #160 | `6d59601` | named |  |
| 97601 | medium | `whole-day-calendar-override-misses-partial-day-closures` | fixed | #146 | `75c48bc` `f00c109` | named | needs the closure intervals configured by governance |
| 97603 | medium | `batch-basket-reuse-newest-component-time-check` | fixed | #164 | `80b544e` | content |  |
| 97605 | medium | `open-admission-counts-winner-gain-as-pool-backing` | accepted | — | `7c67d4c` (docs) | named | accepted risk, no code fix |
| 97649 | medium | `self-liquidation-skips-frozen-close-spread` | accepted | — | `a8188ec` (docs) | content | documented as accepted in `SECURITY.md`, no code fix |
| 97748 | medium | `close-vpi-rebate-netted-against-execution-fee` | fixed | #165 | `ada4218` | content |  |
| 97848 | medium | `mark-loss-truncates-quarantined-unassigned-assets` | fixed | #166 | `bf6bf4c` | content |  |
| 98795 | medium | `liquidation-reserve-ratchets-on-opens` | fixed | #168 | `d4b877e` | content |  |
| 98994 | medium | `pledged-loss-at-zero-principal-reassigns-unassigned-assets` | unclear | #139 / #166 / direct | `a29c43d` `bf6bf4c` `18b874a` | content | three commits change the cited reconcile code; which one kills the exploit is not established |
| 99422 | medium | `frozen-oracle-liquidation-shifts-capped-mark` | accepted | — | `46dec7c` (docs) | named | accepted risk, no code fix |
| 99501 | medium | `post-recapitalization-settlement-strands-recapitalization` | unclear | #139 | `a29c43d` | content | only commit touching the cited lines; not named in the PR |
| 99795 | medium | `withdrawn-free-settlement-waives-close-vpi-charge` | partial | #171 (direct), #167 | `6be330e`, `11e6314` (docs) | named | withdrawal block added; the residual is recorded as accepted risk |
| 97600 | low | `head-only-erc7540-claim-views-return-zero` | fixed | #169 | `a4a410e` | named |  |
| 97602 | low | `treasury-rotation-changes-execution-config-hash` | none found | — | — | — | treasury is still part of the execution config hash at HEAD |
| 97610 | low | `renounce-ownership-latches-degraded-mode` | fixed | #169 | `fef41d8` | named |  |
| 97622 | low | `protection-order-creation-reverts-after-fill` | fixed | #171 (direct) | `7ce1b80` | named |  |
| 97715 | low | `post-wipe-recapitalization-resets-senior-high-water-mark` | fixed | #139 | `a29c43d` | named | squash commit shared by five findings |
| 97733 | low | `binding-order-cancelled-by-withdrawing-free-settlement` | fixed | #171 (direct) | `6be330e` | content | same withdrawal block as 99795 |
| 97833 | low | `commit-carry-escapes-increase-order-limits` | fixed | #141 | `daf2657` | named |  |
| 97836 | low | `liquidation-batch-stops-at-keeper-with-open-position` | none found | — | — | — | batch gas budget constants unchanged at HEAD |
| 97893 | low | `execution-shifts-capped-basket-price` | fixed | #169 | `898a324` | named |  |
| 97971 | low | `self-triggered-protection-collects-carry-outside-ceilings` | fixed | #169 | `fdabe2f` | named |  |
| 98039 | low | `epoch-settlement-turns-losing-open-into-refunded-rejection` | fixed | #157 | `07f1bb7` `c57707e` `1e473c6` `d1013bc` | named |  |
| 98170 | low | `open-preflight-ignores-own-queued-orders` | fixed | #145 | `6899aa1` `68d8944` `a065e93` | named |  |
| 98200 | low | `close-bounds-checked-before-commitment-carry` | fixed | #169 | `b2948cf` | named |  |
| 98575 | low | `withdrawal-health-check-ignores-frozen-window-liquidatability` | none found | — | — | — | withdrawal guard still prices at the unshifted cached mark at HEAD |
| 98727 | low | `withheld-execution-fee-unattributed-in-pool-custody` | none found | — | — | — | fee top-up still capped at free cash with no shortfall record at HEAD |
| 98762 | low | `open-admission-ignores-adverse-confidence-shift` | unclear | #171 (direct) | `e751ac3` | content | commit preview still uses the unshifted mark; the new tolerance band defaults to 0 (25 bps in the testnet release) |
| 98961 | low | `dust-senior-redemption-over-reduces-high-water-mark` | fixed | #142 | `588a781` | named |  |
| 99392 | low | `zero-gross-debit-bound-makes-close-cancellable` | fixed | #171 (direct) | `1615b63` | content |  |
| 99470 | low | `assign-unassigned-assets-credits-junior-while-senior-impaired` | fixed | #160 | `6d59601` | named |  |
| 99551 | low | `close-commitment-router-engine-projection-mismatch` | unclear | #163, #171 (direct) | `3e52aba` `2834705`, `1fdd8fa` | named | PR #163 says "related only"; `1fdd8fa` is a candidate by content |
| 99602 | low | `post-freeze-execution-settles-at-pre-commit-mark` | none found | — | — | — | frozen-oracle skip of both checks unchanged at HEAD |
| 99663 | low | `unfillable-close-lets-dust-partial-bypass-min-notional` | fixed | #169 | `57761d1` | named | `1fdd8fa` is a later follow-up |
| 99931 | low | `protection-on-open-goes-live-already-triggered` | none found | — | — | — | attached protection is still armed without re-validation at HEAD |
| 99933 | low | `partial-close-capped-rebate-erases-carry-debt` | none found | — | — | — | `unsettledCarryAssets` is still zeroed after a partial close at HEAD |

## 5. Shortlist

Worked one bug at a time, starting from criticals whose upstream fix is a single commit.

| bug | severity | impact | fix source | track |
|---|---|---|---|---|
| `partial-close-netting-strips-residual-margin` (#100087) | critical | direct theft of user funds | `b1693a4` (PR #147), whole `src` diff, one file | historical |

Workspace layout: `target_subdir` is `packages` (perps imports the sibling `shared` package), so
patches apply with `-p2` into `lib/target` — certify with `STRIP=2`.

Candidates looked at and deferred: `zero-value-senior-head-defers-junior-exit` (#99756) — its
submitted test forks the deployed Arbitrum Sepolia release, so it needs a local rewrite before it
can be replayed against a patch.

## 6. Dropped candidates

None.

## 7. Certification results

`STRIP=2 ci/certify.sh canaries/plether/perps-v2`, full reconstruction, lab at `57b56f3`,
2026-12-02:

| patch \ PoC | partial-close-netting-strips-residual-margin |
|---|---|
| partial-close-netting-strips-residual-margin | `confirmed` |

One certified bug, so there is no off-diagonal to check yet.

Reference PoC material for the rest: the primary submission of 62 of the 63 findings contains a
forge test (all but low `withheld-execution-fee-unattributed-in-pool-custody`, #98727). Some of
them are fork tests against the deployed testnet release and need porting.
