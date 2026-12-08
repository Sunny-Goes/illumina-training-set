# Reference PoC — frozen-window-senior-exit-strands-fee-principal

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97881, primary report [#97881](https://reports.immunefi.com/plether/97881-sc-high-unredeemable-senior-seed-counted-by-the-junior-withdrawal-covenant-in-housepool-leads-to-temporary-freezing-of-funds-for-at-least-24-hours) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/11a54f6657218f813fdfc19760054774 (`SeedCapturedSeniorPinsJuniorPoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #161, commit(s) `9ce3cc4`; the patch touches 1 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `SeedCapturedSeniorPinsJuniorPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_frozen_window_senior_exit_strands_fee_principal_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

The gist's follow-on file `SeedPinFollowOnPoC.t.sol` is not included.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_frozen_window_senior_exit_strands_fee_principal_frozenSeniorExit_seedCapturesFee_pinsJuniorLp_noSelfClear`.

## Mechanism

Frozen-window Senior exit strands fee principal on the seed floor and pins Junior withdrawals through the covenant. See `../../reports/frozen-window-senior-exit-strands-fee-principal.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/frozen-window-senior-exit-strands-fee-principal.patch`:
the test fails at `Junior value pinned: 0 <= 10000000000` — Junior withdrawals are no longer pinned by the stranded fee principal.
