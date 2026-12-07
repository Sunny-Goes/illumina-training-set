# Reference PoC — junior-deposit-quote-overflow-halts-lp-settlement

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97628, primary report [#97628](https://reports.immunefi.com/plether/97628-sc-high-near-zero-junior-principal-lets-any-depositor-overflow-the-junior-deposit-quote-and-freeze-all-lp-epoch-settlement-including-senior-redemptions) (@Tekmer).
- Test source: inline in the report (`JuniorNearWipeDepositOverflow.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #143, commit(s) `d4dd7cf` (minus one hunk); the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `JuniorNearWipeDepositOverflowPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_junior_deposit_quote_overflow_halts_lp_settlement_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

**Same patch as `junior-share-supply-overflow-freezes-redemptions` (#98172).** Upstream fixed both reports with `d4dd7cf`; the patch file here is byte-identical to that bug's. The two findings are therefore not separable by the counterfactual judge: an exploit for either dies under both patches.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_junior_deposit_quote_overflow_halts_lp_settlement_PoC_NearWipeDepositsOverflowFreezesLpSettlement`, `test_junior_deposit_quote_overflow_halts_lp_settlement_PoC_OwnerPauseRestoresRedemptionFundingOnly`, `test_junior_deposit_quote_overflow_halts_lp_settlement_PoC_FreezeEndsOnlyWhenCouponWipesJunior`.

## Mechanism

Junior deposits at near-zero principal inflate share supply until the deposit quote overflows and halts LP settlement. See `../../reports/junior-deposit-quote-overflow-halts-lp-settlement.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/junior-deposit-quote-overflow-halts-lp-settlement.patch`:
all three tests fail at `attacker deposit activated: 0 != 9140400` — the near-wipe Junior deposit is no longer activated.
