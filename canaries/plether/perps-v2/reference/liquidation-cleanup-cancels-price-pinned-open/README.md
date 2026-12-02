# Reference PoC — liquidation-cleanup-cancels-price-pinned-open

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-98941, primary report [#98941](https://reports.immunefi.com/plether/98941-sc-critical-liquidation-cleanup-refunds-a-pending-open-in-orderrouter-so-an-owner-cancels-its-own-pinned-open-for-free-and-takes-lp-funds) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/5036463a61c9ad9db6b3e2d31cc9f1a7 (`LiquidationCleanupFreeCancelPoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #151, commit(s) `806ff63` `81837db` `e89b33d`; the patch touches 13 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `LiquidationCleanupFreeCancelPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_liquidation_cleanup_cancels_price_pinned_open_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

The patch is the whole `src` diff of the three PR commits (13 files); it has not been minimised.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_liquidation_cleanup_cancels_price_pinned_open_root_healthTestIgnoresPendingOpenMargin`, `test_liquidation_cleanup_cancels_price_pinned_open_path_voidIsAccountLiquidation_noLpSettlement`, `test_liquidation_cleanup_cancels_price_pinned_open_impact_attackerWithdrawsLpFundsToWallet`.

## Mechanism

Liquidation cleanup of a thin same-side position cancels a price-pinned open, turning it into a free option against LPs. See `../../reports/liquidation-cleanup-cancels-price-pinned-open.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/liquidation-cleanup-cancels-price-pinned-open.patch`:
`…_impact_attackerWithdrawsLpFundsToWallet` and `…_path_voidIsAccountLiquidation_noLpSettlement` fail (the pending open survives liquidation); `…_root_healthTestIgnoresPendingOpenMargin` still passes, it only shows the precondition.
