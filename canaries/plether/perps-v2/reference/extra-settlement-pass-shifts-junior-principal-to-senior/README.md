# Reference PoC — extra-settlement-pass-shifts-junior-principal-to-senior

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-99735, primary report [#99735](https://reports.immunefi.com/plether/99735-sc-high-an-extra-permissionless-settlement-pass-lets-senior-exit-with-housepool-junior-principal) (@ChaseTheLight).
- Test source: https://gist.github.com/ChaseTheLight01/84d7371d0832bfe04a2d3747e0cdba53 (`WaterfallObservationCountMovesJuniorPrincipal.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #160, commit(s) `6d59601`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `WaterfallObservationCountMovesJuniorPrincipalTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_extra_settlement_pass_shifts_junior_principal_to_senior_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

The file also defines two derived contracts (`…AtZeroCouponTest`, `…AtReleaseRiskParametersTest`). They keep their names and are not replayed (`--match-contract PocTest`); `…AtReleaseRiskParametersTest` adds one test of its own, which therefore never runs. The gist's library-level differential (`WaterfallCompositionIsObservationDependent.t.sol`) and its own proposed patch are not included.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_extra_settlement_pass_shifts_junior_principal_to_senior_anExtraObservationMovesJuniorPrincipalIntoSenior`, `test_extra_settlement_pass_shifts_junior_principal_to_senior_theHolderReceivesLessAndTheCallerReceivesMore`, `test_extra_settlement_pass_shifts_junior_principal_to_senior_aFullRecoveryWithNoSeniorExitBringsTheBranchesBackTogether`, `test_extra_settlement_pass_shifts_junior_principal_to_senior_aSeniorExitBeforeTheRecoveryLeavesJuniorShort`, `test_extra_settlement_pass_shifts_junior_principal_to_senior_theTransferIsTheWholeJuniorTrancheAtTheReleaseCouponRate`.

## Mechanism

Extra permissionless settlement pass over a value round trip shifts Junior principal to impaired Senior. See `../../reports/extra-settlement-pass-shifts-junior-principal-to-senior.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/extra-settlement-pass-shifts-junior-principal-to-senior.patch`:
all five tests revert with `HousePool__SeniorImpaired()`. Note this includes the submission's control `…aFullRecoveryWithNoSeniorExitBringsTheBranchesBackTogether`: the fix refuses the step the whole scenario is built on, so the kill is at setup rather than at the final assertion.
