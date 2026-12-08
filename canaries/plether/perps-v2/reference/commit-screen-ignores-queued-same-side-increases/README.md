# Reference PoC — commit-screen-ignores-queued-same-side-increases

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-98854, primary report [#98854](https://reports.immunefi.com/plether/98854-sc-critical-missing-pending-order-check-in-cfdengine-addmargin-lets-a-trader-rescue-an-increase-that-fails-its-initial-margin-check-at-its-pinned-price-leading-to-direct-theft-of-user-funds-from) (@deltabear).
- Fix: upstream PR #155, commits `489730b` `e11df30` `1021d3b`; the patch is the whole `src` diff
  of the three commits (22 files under `packages/perps/src`) and has not been minimised.

**This test is authored here, not taken from the submission.** The submitted test
(https://gist.github.com/decies-centena-millia/76fc42461a104f28930ba826871d37df) forks the deployed
Arbitrum Sepolia release and replays three real keeper transactions around the 6 November 2026
payrolls release, so it needs an archive RPC and cannot be replayed against a source patch.

What this reduction keeps and drops:

- **Kept — the plant and the fire**, with the submission's sizes: a 10,000 USDG LONG base with
  3,000 USDG margin; a 100,000 USDG same-side pre-order; a 4,000,000 USDG increase ("arm") margined
  to the commit-screen threshold plus 1 USDG, found with the submission's `_minMargin` bisection on
  the lens preview; then, after the commit, `addMargin(5,000 USDG)` between executing the pre-order
  and the arm. A snapshot runs both branches: without the rescue the arm fails, with it the arm fills.
- **Dropped — the market replay.** No price move, no profit accounting, no keeper-latency data, no
  account/bundler contracts (the three steps run as separate calls, not one bundled transaction),
  and none of the submission's five control scenarios. The test shows the owner deciding the fill
  after the commit, not the resulting LP loss.

`FindingBase.sol` is the same reconstructed fixture used by
`reference/queued-open-fill-or-void-after-price-public` (the `PocBase` contract from the same
researcher's gist for finding #97858, plus `_assertReleaseConfig()` from the #98941 gist).

## Files

- `FindingBase.sol`
- `PocTest.sol`

Test in `PocTest`: `test_commit_screen_ignores_queued_same_side_increases_addMargin_rescue_decides_pinned_increase_after_commit`.

## Mechanism

Commit screen ignores queued same-side increases, so an addMargin rescue turns a failing order into a free price option. See `../../reports/commit-screen-ignores-queued-same-side-increases.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot the test passes. With `fixes/commit-screen-ignores-queued-same-side-increases.patch` it fails at "BUG: a post-commit
addMargin decides whether the pinned arm fills": the added margin protects the existing position
but can no longer fund a queued increase.
