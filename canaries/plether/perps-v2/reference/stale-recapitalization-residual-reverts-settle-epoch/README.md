# Reference PoC — stale-recapitalization-residual-reverts-settle-epoch

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97760, primary report [#97760](https://reports.immunefi.com/plether/97760-sc-high-a-leftover-pendingrecapitalizationassets-residual-reserves-lp-free-cash-and-makes-settlelpepoch-revert-every-time-so-lp-exits-stay-frozen-after-an-honest-recapitalization) (@Web3Vinay).
- Test source: inline in the report (`RecapResidualFreeze.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #139, commit(s) `a29c43d` (squash); the patch is its first pre-squash commit `44cc134`; the patch touches 4 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `PoCRecapResidualFreeze` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_stale_recapitalization_residual_reverts_settle_epoch_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

**Shared patch.** Upstream fixed this finding together with two other certified highs (`stale-recapitalization-residual-reverts-settle-epoch` #97760, `repeated-reconcile-overwrites-senior-high-water-mark` #97844, `recapitalization-lands-in-unassigned-assets` #97968) in one refactor that replaces the reconcile planning library. The three bugs carry the same patch file, so the counterfactual judge cannot tell them apart. The PR's second pre-squash commit (`3137029`, payout-debit bookkeeping) is not needed to kill any of the three exploits and is left out.

**Upstream follow-up (checked 2026-12-07).** Open PR #182 (`ecbc637`) is a second fix for this report and is deployed on testnet in v2.2.0, but is not merged to `master`. The patch here is the merged PR #139 change only: it kills this exploit, but it is not upstream's complete fix. Revisit when #182 merges.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_stale_recapitalization_residual_reverts_settle_epoch_PoC_recapResidualFreezesLpRedemptions`.

## Mechanism

Stale pendingRecapitalizationAssets residual zeroes LP free assets and makes every settleLpEpoch revert. See `../../reports/stale-recapitalization-residual-reverts-settle-epoch.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/stale-recapitalization-residual-reverts-settle-epoch.patch`:
the test fails at `some settlement made progress: 167 != 168` — `settleLpEpoch` no longer reverts on every attempt.
