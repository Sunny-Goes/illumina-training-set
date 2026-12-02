# Reference PoC — oracle-rotation-drops-feed-timestamp-watermarks

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-98014, primary report
  [#98014](https://reports.immunefi.com/plether/98014-sc-critical-oracle-rotation-resets-accepted-per-feed-watermarks) (@TaiChi_Audit_Group).
- Fix: upstream PR #153, commits `1e0cffe` `3281dab`; the patch touches 2 files under
  `packages/perps/src` (one is a comment-only interface change).

**This test is authored here, not taken from the submission.** The submitted test forks Arbitrum
Sepolia, calls the real Pyth contract with guardian-signed payloads read from fixture files under
the repo root, and deploys the release oracle from `script/`. It needs an archive RPC and files
outside the `packages/` subtree, so it cannot be replayed offline against a source patch.

What this reduction keeps and drops:

- **Kept — the root cause.** A live oracle accepts a basket (feed A at 994, feed B at 995) and
  the Engine mark is set to 995. A mixed basket (A at 996, B regressed to 994) is rejected by the
  live oracle with `FeedTimeOutOfOrder`. A fresh oracle for the same Engine, Pool, Pyth and feeds
  — what `finalizeOracleConfig` installs — accepts that same basket as its first live basket.
- **Dropped — the impact path.** The submission goes on to trigger a victim's stop-loss with the
  regressed mark and collect the trigger bounty through the Router and the protection book. This
  test stops at the oracle accepting the regressed component.

It uses the snapshot's `PletherOracle` with the in-tree `MockPyth` and the oracle mocks from
`packages/perps/test/perps/spec/oracle/PletherOracleMocks.sol`, in the style of the in-tree
`LiveBasketWatermark.t.sol`.

## Files

- `PocTest.sol`

Test in `PocTest`: `test_oracle_rotation_drops_feed_timestamp_watermarks_regressed_component_accepted`.

## Mechanism

Oracle rotation installs a fresh oracle with no per-feed timestamps, so a basket mixing stale and
fresh Pyth components is accepted. See `../../reports/oracle-rotation-drops-feed-timestamp-watermarks.md`
for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot the test passes. With
`fixes/oracle-rotation-drops-feed-timestamp-watermarks.patch` it reverts with
`PletherOracle__FeedTimeOutOfOrder(feed B, 994, 995)`: the fresh oracle now uses the Engine mark
time as the floor for its first basket.
