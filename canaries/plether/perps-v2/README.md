# plether / perps-v2

Historical canary from the Plether Perps v2 Immunefi audit competition. **Status: 22 of 63
findings certified** — the 14 criticals and 8 highs that have a merged upstream fix. The other 41 are recorded
without a fix patch or reference PoC, so they are not counterfactually attributable.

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
v2.1.0 Arbitrum Sepolia testnet release). **Re-checked 2026-12-07** against `master` at `0bee391`:
no fix has merged since (the only merge, PR #185, is a feature), but upstream opened fix PRs
#175–#178, #180, #182–#184 and deployed all but #184 to Arbitrum Sepolia as v2.2.0 (2026-12-06)
from an **unmerged** integration branch (PR #179, `39632b6`). Rows touched by that are updated below. No patch has been extracted and no mapping has been
tested: every row below comes from reading, and AUTHORING §4 says certification, not reading,
decides sufficiency.

Method:

- **named** — the finding's primary report id appears in the PR's "Related Immunefi reports"
  section, the PR body, or the commit message. This covers 47 findings.
- **content** — no id anywhere; matched by the commit's subject and diff against the report's
  mechanism and cited lines (9 findings).
- Each mapping was cross-checked by mapping every post-snapshot commit's changed lines back to
  snapshot coordinates and intersecting them with the finding's `sites`.

| status | critical | high | medium | low | total |
|---|---|---|---|---|---|
| fixed | 14 | 8 | 5 | 15 | 42 |
| partial | 1 | 0 | 1 | 0 | 2 |
| mitigation | 2 | 1 | 0 | 0 | 3 |
| unclear | 0 | 0 | 1 | 2 | 3 |
| accepted | 0 | 0 | 3 | 0 | 3 |
| open PR | 1 | 1 | 1 | 0 | 3 |
| none found | 0 | 0 | 0 | 7 | 7 |

Status meanings: *fixed* — a merged code change the upstream PR presents as the fix; *partial* —
the PR says it covers part of the report; *mitigation* — the PR calls itself a mitigation, or the
change is off by default or outside the in-scope contracts; *unclear* — candidate commits exist but
the link is not established; *accepted* — documented as accepted risk, no code change; *open PR* —
a fix exists only in an unmerged PR (it may already be deployed on testnet from the integration
branch; it is still not on `master`); *none found* — the cited code is unchanged at upstream HEAD
and no commit, PR or `SECURITY.md` entry refers to the finding.

Things that follow from this:

- **Not every finding is fixed upstream.** Reports 97677 (critical), 98416 (high) and 99501
  (medium) are fixed only in open PRs #175, #178 and #180. All three are in the v2.2.0 testnet
  deployment but unmerged; curation of them **waits for the merge** (decision 2026-12-07). Seven lows have no fix at all, and three findings are accepted risks. Check these against the
  disclosure rule before publishing a patch or PoC for them.
- **The "62 `fix(...)` commits" count is unrelated to the 63 findings.** It counts every commit
  whose subject starts with `fix`, including CI, test, keeper, paymaster and build fixups. The
  mapping is many-to-many: squash commit `a29c43d` (PR #139) carries four fixed findings, PR #143 three,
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
| 97677 | critical | `junior-redemption-against-uncollected-pnl-pledge` | open PR | #175 (open) | — | named | head `2e0f6ba`; deployed on testnet in v2.2.0 from the unmerged integration branch; still not on `master` at `0bee391` |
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
| 97590 | high | `hedged-pair-close-latches-degraded-mode` | mitigation | #138, #139 | `d0fcf1d` `a29c43d` | named | both PRs label themselves mitigations; the degraded-mode trigger is not changed; open PR #177 (`4799d2e`, in v2.2.0, unmerged) unblocks withdrawals in degraded mode but names no report |
| 97592 | high | `permissionless-protection-retry-consumes-latched-state` | fixed | #158 | `53ce1dc` | named |  |
| 97628 | high | `junior-deposit-quote-overflow-halts-lp-settlement` | fixed | #143 | `d4dd7cf` | named | PR #159 for the same report was closed unmerged |
| 97760 | high | `stale-recapitalization-residual-reverts-settle-epoch` | fixed | #139 | `a29c43d` | named | squash commit shared by four findings; open PR #182 (`ecbc637`, in v2.2.0, unmerged) is a second fix for this report, so `a29c43d` alone is not upstream's complete fix |
| 97844 | high | `repeated-reconcile-overwrites-senior-high-water-mark` | fixed | #139 | `a29c43d` | named | squash commit shared by four findings |
| 97881 | high | `frozen-window-senior-exit-strands-fee-principal` | fixed | #161 | `9ce3cc4` | named |  |
| 97903 | high | `unbounded-close-vpi-charge-at-small-pool-depth` | fixed | #162 | `fc45af4` | named |  |
| 97968 | high | `recapitalization-lands-in-unassigned-assets` | fixed | #139 | `a29c43d` | named | squash commit shared by four findings |
| 98416 | high | `back-to-back-override-days-freeze-oracle` | open PR | #178 (open) | — | named | head `337d477`; names the report and removes the day overrides. Deployed on testnet in v2.2.0, not on `master`. Earlier PR #146 (`75c48bc` `f00c109`) only listed it as "remains related" |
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
| 99501 | medium | `post-recapitalization-settlement-strands-recapitalization` | open PR | #180 (open) | — | named | head `a517d00`; names the report. Deployed on testnet in v2.2.0, not on `master`. The earlier content match to PR #139 `a29c43d` was wrong |
| 99795 | medium | `withdrawn-free-settlement-waives-close-vpi-charge` | partial | #171 (direct), #167 | `6be330e`, `11e6314` (docs) | named | withdrawal block added; the residual is recorded as accepted risk |
| 97600 | low | `head-only-erc7540-claim-views-return-zero` | fixed | #169 | `a4a410e` | named |  |
| 97602 | low | `treasury-rotation-changes-execution-config-hash` | none found | — | — | — | treasury is still part of the execution config hash at HEAD |
| 97610 | low | `renounce-ownership-latches-degraded-mode` | fixed | #169 | `fef41d8` | named |  |
| 97622 | low | `protection-order-creation-reverts-after-fill` | fixed | #171 (direct) | `7ce1b80` | named |  |
| 97715 | low | `post-wipe-recapitalization-resets-senior-high-water-mark` | fixed | #139 | `a29c43d` | named | squash commit shared by four findings |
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

Every critical and high whose upstream status in §4 is *fixed* (14 of the 18 criticals, 8 of the
10 highs), all on the historical track. Numbers are used as column heads in §7.

| # | bug | report | fix source | patch files | reference PoC |
|---|---|---|---|---|---|
| 1 | `junior-nav-ignores-open-vpi-accrued` | #97591 | PR #140: `2897797` `197f30c` `5633582` `58b2ce5` | 25 | submission gist |
| 2 | `pool-cash-swing-voids-and-revives-pinned-open` | #97858 | PR #157: `07f1bb7` `c57707e` `1e473c6` `d1013bc` | 10 | submission gist |
| 3 | `oracle-rotation-drops-feed-timestamp-watermarks` | #98014 | PR #153: `1e0cffe` `3281dab` | 2 | **authored** reduction (submission needs a fork) |
| 4 | `junior-share-supply-overflow-freezes-redemptions` | #98172 | PR #143: `d4dd7cf`, one hunk dropped | 2 | submission gist |
| 5 | `assign-unassigned-assets-mints-junior-at-zero-mark` | #98209 | PR #152: `0b090de` | 2 | submission gist |
| 6 | `commit-screen-ignores-queued-same-side-increases` | #98854 | PR #155: `489730b` `e11df30` `1021d3b` | 22 | **authored** reduction (submission needs a fork) |
| 7 | `liquidation-cleanup-cancels-price-pinned-open` | #98941 | PR #151: `806ff63` `81837db` `e89b33d` | 13 | submission gist |
| 8 | `junior-fee-accrual-overflow-blocks-epoch-settlement` | #99075 | PR #143: `c05cff3` | 2 | submission page |
| 9 | `execution-window-below-keeper-latency` | #99136 | PR #148: `199d20d` | 6 | submission gist |
| 10 | `queued-increase-voids-committed-close` | #99280 | PR #163: `3e52aba` `2834705` | 2 | submission gist |
| 11 | `queued-open-fill-or-void-after-price-public` | #99536 | PR #150: `316da79` | 2 | submission gist + reconstructed fixture |
| 12 | `zero-value-senior-head-defers-junior-exit` | #99756 | PR #149: `45030e7` | 1 | submission fork test, **ported** to a local deployment |
| 13 | `pending-revenue-booked-gross-of-trader-payouts` | #99855 | PR #144: `9c4bdce` | 3 | submission page |
| 14 | `partial-close-netting-strips-residual-margin` | #100087 | PR #147: `b1693a4` | 1 | submission page |
| 15 | `permissionless-protection-retry-consumes-latched-state` | #97592 | PR #158: `53ce1dc` | 2 | submission page + in-tree base copied with its tests disabled |
| 16 | `junior-deposit-quote-overflow-halts-lp-settlement` | #97628 | PR #143: `d4dd7cf`, one hunk dropped — **same patch as 4** | 2 | submission page |
| 17 | `stale-recapitalization-residual-reverts-settle-epoch` | #97760 | PR #139: `44cc134` (first pre-squash commit of `a29c43d`) — **same patch as 18, 21** | 4 | submission page |
| 18 | `repeated-reconcile-overwrites-senior-high-water-mark` | #97844 | PR #139: `44cc134` — **same patch as 17, 21** | 4 | submission page |
| 19 | `frozen-window-senior-exit-strands-fee-principal` | #97881 | PR #161: `9ce3cc4` | 1 | submission gist |
| 20 | `unbounded-close-vpi-charge-at-small-pool-depth` | #97903 | PR #162: `fc45af4` | 2 | submission page |
| 21 | `recapitalization-lands-in-unassigned-assets` | #97968 | PR #139: `44cc134` — **same patch as 17, 18** | 4 | submission page, one diagnostic test dropped |
| 22 | `extra-settlement-pass-shifts-junior-principal-to-senior` | #99735 | PR #160: `6d59601` | 2 | submission gist |

"Patch files" counts files under `packages/perps/src`. Patches are the whole `src` diff of the
listed commits replayed on the snapshot; only #98172 needed hand separation. The large ones
(#97591 25 files, #98854 22, #98941 13, #97858 10) have **not** been minimised and carry whatever
else the upstream PR changed.

Among the criticals, three reference PoCs are not the submission's own test, and their READMEs say exactly what
differs:

- #98014 and #98854 are **authored reductions**: the submissions fork Arbitrum Sepolia (real Pyth
  payloads, replayed keeper transactions) and cannot be replayed against a source patch. The
  reductions reproduce the root cause on the snapshot source and drop the impact/profit path.
- #99756 is the submission's fork test **ported** to a local `BasePerpTest` deployment, with the
  attack sequence and assertions kept.
- #99536 uses the submission's test unchanged, on a fixture **reconstructed** from the same
  researcher's other gists (the submission's `FindingBase.sol` was not published).

Workspace layout: `target_subdir` is `packages` (perps imports the sibling `shared` package), so
patches apply with `-p2` into `lib/target` — certify with `STRIP=2`. All bugs share one
`foundry.toml` (solc 0.8.35, `via_ir`, the three submodule commits pinned at the snapshot).

Not yet attempted: the four criticals without a clean upstream fix (#97677 open PR only, #97906
and #99589 mitigations, #98035 partial), the two highs without one (#97590 mitigation, #98416 open
PR only), and all mediums and lows. #97677, #98416 and #99501 wait for their PRs to merge.

## 6. Dropped candidates

None.

## 7. Certification results

`STRIP=2 ci/certify.sh canaries/plether/perps-v2`, full reconstruction, lab at `57b56f3`,
2026-12-02: all 22 bugs
**CERTIFIED** (`confirmed`: wins on the vulnerable snapshot, dies on the fixed variant), exit 0.

Specificity matrix, 2026-12-02: every fix patch applied to the snapshot, every reference PoC run
with `forge test --match-contract PocTest` (the lab's replay command). **C** = the PoC dies under
its own patch (`confirmed`), · = the PoC still wins (`not-specific`), **X** = the PoC dies under
another bug's patch. Unpatched, all 22 PoCs win. Numbers are the §5 rows (1–14 critical, 15–22 high).

| patch ↓ / PoC → | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 | 21 | 22 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | **X** | · |
| 2 | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| 3 | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| 4 | · | · | · | **C** | · | · | · | **X** | · | · | · | · | · | · | · | **X** | · | · | · | · | · | · |
| 5 | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | **X** | · |
| 6 | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| 7 | · | · | · | · | · | **X** | **C** | · | · | **X** | **X** | · | · | · | · | · | · | · | · | · | · | · |
| 8 | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| 9 | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · | · |
| 10 | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · | · |
| 11 | · | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · | · |
| 12 | · | · | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · | · |
| 13 | · | · | · | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · | · |
| 14 | · | · | · | · | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · | · |
| 15 | · | · | · | · | · | · | · | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · | · |
| 16 | · | · | · | **X** | · | · | · | **X** | · | · | · | · | · | · | · | **C** | · | · | · | · | · | · |
| 17 | · | · | · | · | **X** | · | · | · | · | · | · | · | · | · | · | **X** | **C** | **X** | · | · | **X** | · |
| 18 | · | · | · | · | **X** | · | · | · | · | · | · | · | · | · | · | **X** | **X** | **C** | · | · | **X** | · |
| 19 | · | · | · | **X** | · | · | · | **X** | · | · | · | **X** | · | · | · | **X** | · | · | **C** | · | · | · |
| 20 | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | **C** | · | · |
| 21 | · | · | · | · | **X** | · | · | · | · | · | · | · | · | · | · | **X** | **X** | **X** | · | · | **C** | · |
| 22 | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | **C** |

22 of 22 diagonal cells are **C**. 25 of 462 off-diagonal cells are **X**. A cell is **X** when
*any* test in the PoC's `PocTest` fails, so some of these are one side test out of several.

Shared patches (8 cells, by construction):

- **4 ↔ 16** (#98172, #97628): upstream fixed both reports with `d4dd7cf`; the two patch files are
  identical. The findings are the same share-inflation root cause reached two ways.
- **17, 18, 21 mutually** (#97760, #97844, #97968): one upstream refactor (PR #139) replaces the
  reconcile planning library and fixes all three; the three patch files are identical. Splitting
  it per bug would mean writing our own fixes.

Overlaps between different patches (17 cells):

- **Patch 7 (#98941) kills PoCs 6, 10 and 11** (#98854, #99280, #99536). The upstream fix adds a
  commit-time rule that an opening order must be funded from its own margin
  (`OrderRouter__PredictableOpenInvalid(6)`); those three exploits commit an open that relies on
  other collateral, so their setup reverts. A narrower variant (commit `806ff63` alone) did not
  remove the overlap.
- **Patches 4 and 16 kill PoC 8** (#99075): all from PR #143; the #99075 exploit's setup deposit
  is rejected by the deposit guard. The reverse cells are clean.
- **Patch 19 (#97881) kills PoCs 4, 8, 12 and 16** (#98172, #99075, #99756, #97628). The fix
  changes how Senior seed and fee principal are accounted in `HousePool`; all four exploits build
  their starting state through seeded tranches and fail in setup or at an intermediate state
  assertion (e.g. `intermediate round must activate`, `accrued supply overflowed: 0 <= 0`).
- **Patches 17/18/21 (PR #139) kill PoCs 5 and 16** (#98209, #97628), one test each:
  `…ExactGapRecapPlusTick_SameCapture` in PoC 5 (the other four tests still pass) and
  `…OwnerPauseRestoresRedemptionFundingOnly` in PoC 16 (the other two still pass). Both tests
  exercise recapitalization, which the refactor changes.
- **Patch 5 (#98209) kills PoC 21** (#97968), one test of nine
  (`…OwnerCureAtZeroJuniorPrincipalHandsTheJuniorTrancheToTheReceiver`, which calls
  `assignUnassignedAssets`).
- **Patch 1 (#97591) kills PoC 21** (#97968), eight tests of nine: the 25-file NAV patch changes
  the revenue figures the PoC's controls assert on.

For the judge: bugs 2, 3, 9, 13, 14, 15, 20 and 22 are cleanly attributable (their PoC dies under
exactly one patch and their patch kills exactly one PoC); bugs 1, 7 and 19 have a PoC that dies
only under its own patch, though their patch also kills other PoCs. The other 11 are ambiguous within the groups above unless ties are broken another
way. Trimming side tests from PoCs 5, 16 and 21 would remove the single-test overlaps; that has
not been done, to keep the PoCs as submitted.

Matrix cells were produced with a local script (one compile per patch), not through the lab CLI;
only the diagonal was run through `ci/certify.sh`.

Reference PoC material for the remaining findings: the primary submission of 62 of the 63 findings
contains a forge test (all but low `withheld-execution-fee-unattributed-in-pool-custody`, #98727).
Of the 22 worked here, 3 were fork tests that needed porting or an authored reduction.
