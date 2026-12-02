# Reference PoC — junior-fee-accrual-overflow-blocks-epoch-settlement

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99075, primary report [#99075](https://reports.immunefi.com/plether/99075-sc-critical-junior-maintenance-fee-overflows-accruedtotalsupply-once-junior-supply-is-near-2-256-so-every-settlelpepoch-reverts-forever-and-the-owner-cannot-turn-the-fee-off) (@Web3Vinay).
- Test source: inline in the submission page, extracted 2026-12-02.
- Fix: upstream PR #143, commit(s) `c05cff3`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `JuniorFeeSupplyOverflowPermanentFreezeTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_junior_fee_accrual_overflow_blocks_epoch_settlement_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

PR #143 carries two findings. This patch is commit `c05cff3` only (the fee-share cap); the deposit guards of `d4dd7cf` belong to `junior-share-supply-overflow-freezes-redemptions`.

**Specificity caveat:** this PoC also dies under the sibling patch (its setup deposit is rejected by the new deposit guard), so the pair is not cleanly separable in that direction. The sibling PoC does not die under this patch.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_junior_fee_accrual_overflow_blocks_epoch_settlement_N06_feeOverflowPermanentFreeze`.

## Mechanism

Junior maintenance-fee accrual overflows a pumped Junior share supply and permanently blocks all LP epoch settlement. See `../../reports/junior-fee-accrual-overflow-blocks-epoch-settlement.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/junior-fee-accrual-overflow-blocks-epoch-settlement.patch`:
the test fails at "accrued supply overflowed: 0 <= 0" — fee shares are capped, so the overflow state the exploit needs is never reached.
