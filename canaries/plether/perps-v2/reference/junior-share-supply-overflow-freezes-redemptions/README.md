# Reference PoC — junior-share-supply-overflow-freezes-redemptions

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-98172, primary report [#98172](https://reports.immunefi.com/plether/98172-sc-critical-unbounded-junior-share-amplification-reaches-terminal-supply-and-permanently-freezes-lp-funds) (@Ailenia).
- Test source: https://gist.github.com/niafreu/1edc4591464ce23acf143dd9398bf2af (`JuniorVirtualShareTerminalFreezeExperiment.t.sol` + its base `JuniorVpiSupplyOverflowFreezePoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #143, commit(s) `d4dd7cf` (minus one hunk); the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `JuniorVirtualShareTerminalFreezeExperimentTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_junior_share_supply_overflow_freezes_redemptions_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

**Hand-separated.** `d4dd7cf` sits on top of sibling commit `c05cff3` (finding #99075). One hunk of `d4dd7cf` only swaps a literal introduced by `c05cff3` for the new `MAX_SHARE_SUPPLY` constant; it does not apply at the snapshot and was dropped. The gist's lower-capital variant (two more files) is not included.

## Files

- `JuniorVpiSupplyOverflowFreezePoC.sol`
- `PocTest.sol`

Tests in `PocTest`: `test_junior_share_supply_overflow_freezes_redemptions_ExactRawSupplyTerminalStatePermanentlyFreezesJuniorRedemption`.

## Mechanism

Coupon-drained Junior principal lets repeated deposits push share supply into the VIRTUAL_SHARES overflow band, freezing redemptions. See `../../reports/junior-share-supply-overflow-freezes-redemptions.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/junior-share-supply-overflow-freezes-redemptions.patch`:
the test reverts with `TrancheVault__DepositEpochNotFinalized()` — the dust-priced deposit that inflates supply is rejected.
