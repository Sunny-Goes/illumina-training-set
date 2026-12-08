# Reference PoC — permissionless-protection-retry-consumes-latched-state

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97592, primary report [#97592](https://reports.immunefi.com/plether/97592-sc-high-permissionless-atomic-protection-retries-prevent-owners-from-repairing-close-limits-and-freeze-position-margin-for-over-24-hours) (@go4ko).
- Test source: inline in the report (`PositionProtectionAtomicRetryRace.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #158, commit(s) `53ce1dc`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `PositionProtectionAtomicRetryRaceTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_permissionless_protection_retry_consumes_latched_state_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

**Base fixture copied with its tests disabled.** The submission inherits the in-tree `test/perps/spec/trader/PositionProtection.t.sol`, which carries 104 tests of its own. Inheriting it directly would replay all of them under `PocTest`. `PositionProtectionBase.sol` is that file at the snapshot with its relative imports rewritten to `target/perps/...` and every `test*` function renamed `disabled_test*`; nothing else differs.

## Files

- `PocTest.sol`
- `PositionProtectionBase.sol`

Tests in `PocTest`: `test_permissionless_protection_retry_consumes_latched_state_AtomicRetryCanBlockOwnerRecoveryAndExitForMoreThan24Hours`.

## Mechanism

Permissionless retryPositionProtectionClose consumes the Latched state before the owner can amend unexecutable close limits. See `../../reports/permissionless-protection-retry-consumes-latched-state.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/permissionless-protection-retry-consumes-latched-state.patch`:
the test fails with `next call did not revert as expected`: after the fix the owner's `amendLatchedPositionProtectionCloseLimits` call succeeds, so the attacker no longer holds the protection in `Triggered`.
