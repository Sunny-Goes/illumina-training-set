# Reference PoC — zero-value-senior-head-defers-junior-exit

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99756, primary report [#99756](https://reports.immunefi.com/plether/99756-sc-critical-a-zero-value-senior-head-defers-a-junior-exit-while-admitting-a-new-junior-lp) (@unineko).
- Test source: inline in the submission page (`finding10_poc.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #149, commit(s) `45030e7`; the patch touches 1 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `Finding10StandaloneForkPoc` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_zero_value_senior_head_defers_junior_exit_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

**Ported from a fork test.** The submission forks the deployed Arbitrum Sepolia release, which cannot be replayed against a source patch. This version deploys the snapshot source through `BasePerpTest` with the same seed-only pool (1 USDG Senior seed, 1 USDG Junior seed, no other LPs). Removed: the fork setup, the codehash and chain-id checks, the `ArbSys` shim, and the two release-cap assertions (`maxSeniorExposureAssets`, `maxSeniorShareBps`). The attack sequence, all timestamps and every other assertion are the submission's. The submission's second, recent-state fork test is not ported.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_zero_value_senior_head_defers_junior_exit_Finding10_ZeroSeniorDustHeadTransfersVictimFrozenFeeToAttacker`.

## Mechanism

Queued zero-value Senior head defers a fundable Junior exit into the frozen fee while a new Junior LP enters. See `../../reports/zero-value-senior-head-defers-junior-exit.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/zero-value-senior-head-defers-junior-exit.patch`:
the test fails at "the worthless Senior head remains queued" — the zero-value head is refunded and the Junior exit is funded in the same pass.
