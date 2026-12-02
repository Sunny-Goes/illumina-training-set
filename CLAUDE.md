# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A **data repository**, not an application: curated *canary* codebases (real Solidity protocols
pinned at a commit where known bugs are provably present) used to evaluate the `illumina`
smart-contract auditor via the `illumina-lab` harness (both at github.com/Sunny-Goes). There is no
build, lint, or unit-test suite. The only executable check is **certification**: for every bug,
its reference exploit must *win* on the pinned snapshot and *die* once that bug's fix patch is
applied (the lab's `counterfactual` verdict must be `confirmed`).

Authoritative docs, read before touching a canary:
- `AUTHORING.md` — the step-by-step curation methodology, checklist, and the **schema reference**
  for `canary.json` / `bugs.json` (§9). The lab validates both with `extra="forbid"`: an unknown
  key fails at load time.
- `canaries/vechain-stargate/hayabusa/README.md` — worked curation record for the *historical*
  track; `canaries/honk/precompile-success-unchecked/README.md` — the *seeded* track (includes the
  patch-regeneration recipe).

## Commands

Prereqs: [foundry](https://getfoundry.sh), Python 3, and the lab CLI
(`pip install git+https://github.com/Sunny-Goes/illumina-lab.git`, or a local checkout).

```bash
# certify one canary (reconstructs a fresh forge workspace from canary data + pinned deps)
ci/certify.sh canaries/vechain-stargate/hayabusa

# use a local lab checkout instead of an installed CLI (absolute paths — uv changes CWD)
LAB_CMD="uv run --directory /abs/path/to/illumina-lab illumina-lab" ci/certify.sh canaries/honk/precompile-success-unchecked

# dev fast path: skip reconstruction, replay inside an existing PoC workspace
CERTIFY_WORKSPACE=/abs/path/to/workspace ci/certify.sh <canary-dir>

# check a fix patch applies at the snapshot (PoC-workspace layout: -p3 into lib/target;
# full target clone: -p1 into .)
git apply --check -p3 --directory lib/target canaries/<codebase>/<snapshot>/fixes/<bug>.patch

# replay a single bug's PoC by hand inside a workspace
forge test --match-test test_<bug>_
```

`certify.sh` env knobs: `LAB_CMD`, `CERTIFY_WORKSPACE`, `STRIP`/`TARGET_DIR` (default `3` /
`lib/target`), `SUBDIR` (default: `target_subdir` from `canary.json`, else `barretenberg/sol`).
It exits 2 if the canary has no bug carrying both `fix` and `reference_poc`.

`certify.sh` behaviours worth knowing before debugging a red run:
- Reconstruction builds one workspace per canary from the **first** certifiable bug's
  `reference/<bug>/foundry.toml`; every bug in a canary must therefore share the same toolchain
  and dependency pins.
- Only top-level `*.sol` files of `reference/<bug>/` are copied into `test/` (no subdirectories).
- The lab replays `forge test --match-contract PocTest`, so the reference test contract **must be
  named `PocTest`**. Any other name runs zero tests, forge exits 0, and both legs read as a win
  (`not-specific`).
- `STRIP` must match `target_subdir` depth: `packages/contracts` → 3 (default), plether's
  `packages` → `STRIP=2`.
- Any verdict other than `confirmed` — including a lab crash or unparsable output — prints
  `FAILED (verdict: …)`. An empty verdict means the lab CLI itself failed; rerun the
  `$LAB_CMD counterfactual <workspace> --patch … --strip 3 --target-dir lib/target` line by hand.
- The reconstructed workspace (`/tmp/canary-certify-XXXX`, path printed at start) is left on disk;
  reuse it via `CERTIFY_WORKSPACE` to iterate without refetching.
- Without `target_subdir` in `canary.json` the fetched subtree silently defaults to
  `barretenberg/sol` (the honk layout) — set it for any other codebase.

CI (`.github/workflows/certify.yml`) runs on changes under `canaries/**`, `ci/**`, or the workflow
itself, but it certifies an **explicit list** of canaries. A new certified canary must be added
there as its own `run: ci/certify.sh …` step.

## Architecture: how the pieces fit

### One canary = `canaries/<codebase>/<snapshot>/`

| path | side | role |
|---|---|---|
| `canary.json` | execution (auditor may see) | pointer only: `id` (= `<codebase>-<snapshot>`, must equal the dir path), `pack`, `target`, 40-hex `snapshot_sha`, `links` (**`links[0]` is the git remote certify fetches from**), optional `target_subdir`. **Never a `bugs` key.** |
| `bugs.json` | judge only | ground truth rows: `id`, `files`, `severity`, `win`, `source`, `notes`, `fix`, `reference_poc`, `sites` |
| `fixes/<bug>.patch` | judge only | one minimal, semantics-only patch per bug; paths are full repo-relative (`a/packages/contracts/…`) |
| `reference/<bug>/` | judge only | `PocTest.sol` (+ optional control test), `foundry.toml`, `README.md` |
| `README.md` | — | the reproducibility record (sources, correspondence, dedup, fix mapping, dropped candidates, certification matrix) |

Path bases differ by file: `bugs.json` `files` and `sites[].file` are relative to the audited
source subtree (vechain: `contracts/Stargate.sol`; honk: `utils.sol`), while patch paths are full
repo-relative.

The audited source is never stored here; it is fetched by SHA (sparse, blob-filtered) at
certification time.

### The leak rule

Ground truth (`bugs.json`, `fixes/`, `reference/`, and plether's `insights.json` / `reports/`) must never be reachable from any code path the
auditor fetches. Everything in those files is for the judge. `canary.json` is the only file the
execution side may read, so it carries no bug information.

### The counterfactual contract (drives every convention)

Attribution is an experiment: a PoC that wins unpatched and dies under bug X's fix exploited bug X.
Consequences:
- **Reference PoC convention is inverted from normal tests**: the test *passes while the bug is
  present* and *fails once the fix is applied*.
- **Per-bug tests**: name them `test_<bug>_…` so one bug can be replayed in isolation; one dying
  test otherwise fails the whole run and blurs attribution. In reconstruction mode `certify.sh`
  copies only one `reference/<bug>/*.sol` set into `test/` per bug.
- **Full-fix rule**: a patch carries every upstream hunk needed to kill the exploit, nothing
  conceptually unrelated (no renames, moves, signature changes — a build-breaking patch reads as
  `patch-incompatible`, never as a kill). Reading does not decide sufficiency; certification does.
- **Specificity**: every patch × every reference PoC should be `confirmed` on the diagonal and
  `not-specific` elsewhere; record the matrix in the canary README.

### Workspace layout the reference PoCs assume

- `lib/target/` = the in-repo subtree named by `target_subdir` (e.g. `packages/contracts`), rooted
  so in-tree mocks' relative imports resolve; remapped as `target/=lib/target/`.
- Dependencies are pinned soldeer-style in `reference/<bug>/foundry.toml` with `version`/`git`/`rev`
  and manual remappings under `dependencies/<name>-<version>/`. `certify.sh` parses exactly that
  `{ version = …, git = …, rev = … }` shape to fetch them, so keep the format.
- Patch strip depth follows from the patch paths: `-p3` maps `a/packages/contracts/contracts/X.sol`
  onto `lib/target/contracts/X.sol`.

### Bug rows: what each field unlocks

- `fix` alone → counterfactually attributable but **uncertified**.
- `fix` + `reference_poc` → certified by CI.
- neither → recorded-but-unverifiable; allowed, must be flagged in the README
  (the `honk/*` entries other than `precompile-success-unchecked` are in this state).
- A canary may be mostly **inventory**: `canaries/plether/perps-v2` records 63 findings, of which
  only those with a patch + reference PoC are certified. It also carries judge-side extras
  (`insights.json`, `reports/`), and its uncertified rows have `sites` with
  `kind: "report-cited"` taken from report citations rather than a fix diff. Promoting a bug
  means adding its patch + reference PoC and replacing those with preimage `sites`. Its
  `bugs.json` is hand-formatted (one site per line): edit rows textually, do not re-dump it.
- `sites` come from the fix diff's preimage hunks (1-based `[start, end]` in the *pre-fix* code);
  `kind: "context"` when the fix only adds lines.

## Curation rules that are easy to violate

- **Presence is trigger-verified, not code-shape-verified.** Trace how the exploit fires at the
  snapshot; a fix that references a later code state is a dropped candidate (see the
  F-2026-14785 entry in the vechain README).
- **Disclosure**: only finished programs with deployed fixes. Nothing live-and-unpatched.
- **Snapshot correspondence**: competition repos are squashed; bind them blob-for-blob to an
  upstream commit and record it in the README.
- Upstream fixes usually land inside giant release-sync commits; per-bug patches are hunk
  subsets, hand-separated from entangled features, then re-checked with `git apply --check`.
