# Reference PoC — unbounded-close-vpi-charge-at-small-pool-depth

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-97903, primary report [#97903](https://reports.immunefi.com/plether/97903-sc-high-close-vpi-is-unbounded-at-small-nonzero-net-pool-depth-a-healthy-close-or-keeper-triggered-stop-loss-loses-the-whole-account-balance-in-degraded-mode) (@Nyko).
- Test source: inline in the report (`VpiSweepCompact.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #162, commit(s) `fc45af4`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `VpiSweepCompactTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_unbounded_close_vpi_charge_at_small_pool_depth_`, and relative fixture imports point at the in-tree
`target/perps/test/...` paths.

Two of the five tests are the submission's controls (`…_b_ControlZeroDepth`, `…_c_ControlRecapitalized`) and pass on both legs.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_unbounded_close_vpi_charge_at_small_pool_depth_a_OwnCloseSwept`, `test_unbounded_close_vpi_charge_at_small_pool_depth_b_ControlZeroDepth`, `test_unbounded_close_vpi_charge_at_small_pool_depth_c_ControlRecapitalized`, `test_unbounded_close_vpi_charge_at_small_pool_depth_d_KeeperStopLossSwept`, `test_unbounded_close_vpi_charge_at_small_pool_depth_e_FiniteLimitNoExit`.

## Mechanism

Unbounded close VPI charge at small positive pool depth empties healthy minority- side accounts. See `../../reports/unbounded-close-vpi-charge-at-small-pool-depth.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/unbounded-close-vpi-charge-at-small-pool-depth.patch`:
`…_a_OwnCloseSwept` and `…_d_KeeperStopLossSwept` fail at `19200000 <= 48000000000` (the close charge is bounded) and `…_e_FiniteLimitNoExit` fails at `1 != 8`; the two controls still pass.
