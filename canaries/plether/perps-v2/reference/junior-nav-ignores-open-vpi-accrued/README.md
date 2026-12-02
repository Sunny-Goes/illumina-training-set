# Reference PoC — junior-nav-ignores-open-vpi-accrued

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-97591, primary report [#97591](https://reports.immunefi.com/plether/97591-sc-critical-housepool-prices-junior-entry-and-exit-with-open-positions-refundable-vpi-in-nav-so-a-trading-lp-takes-incumbent-junior-principal-each-cycle) (@xylz).
- Test source: https://gist.github.com/Xylzlol/8b19f2fcbf56e462c2f569e64a234533 (`JuniorNavSignedVpi.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #140, commit(s) `2897797` `197f30c` `5633582` `58b2ce5`; the patch touches 25 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `JuniorNavSignedVpiTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_junior_nav_ignores_open_vpi_accrued_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

The patch is the whole `src` diff of PR #140 (25 files, including three new files) and has not been minimised. PR #140 also covers the share-pricing part of critical #98035 (`open-vpi-rebate-no-lifetime-floor`), so this patch is expected to interact with any future PoC for that finding.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_junior_nav_ignores_open_vpi_accrued_attack_prepaidVpiExitPremium`, `test_junior_nav_ignores_open_vpi_accrued_attack_rebateEntryDiscountAgainstOrdinarySkew`, `test_junior_nav_ignores_open_vpi_accrued_attack_exitPremiumAtUnchangedDepth`, `test_junior_nav_ignores_open_vpi_accrued_attack_depthAmplifiedRebate`, `test_junior_nav_ignores_open_vpi_accrued_attack_depthAmplifiedRebateAtBound`, `test_junior_nav_ignores_open_vpi_accrued_attack_repeatedCycles`, `test_junior_nav_ignores_open_vpi_accrued_negative_tradingLegAloneLoses`, `test_junior_nav_ignores_open_vpi_accrued_negative_vpiNeutralNavRemovesTheGain`, `test_junior_nav_ignores_open_vpi_accrued_control_lpRoundTripOnly`.

## Mechanism

Junior NAV ignores open positions' signed vpiAccrued, letting a trader who is also an LP extract incumbent principal. See `../../reports/junior-nav-ignores-open-vpi-accrued.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/junior-nav-ignores-open-vpi-accrued.patch`:
the six `…_attack_…` tests fail with "attacker profits: <negative> <= 0"; `…_negative_vpiNeutralNavRemovesTheGain` also fails (its harness no longer fits the patched engine); the two remaining control tests pass.
