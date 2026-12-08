# Reference PoC — queued-open-fill-or-void-after-price-public

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99536, primary report [#99536](https://reports.immunefi.com/plether/99536-sc-critical-missing-pending-order-check-in-cfdengine-settletraderclaim-lets-an-owner-cancel-its-own-pinned-open-after-the-fill-price-is-public-leading-to-direct-theft-of-lp-funds) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/80609647ee4d96fdc7eb212a4f7b73c5 (`SettleTraderClaimSystemDriven.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #150, commit(s) `316da79`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `SettleTraderClaimSystemDrivenTest` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_queued_open_fill_or_void_after_price_public_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

**Reconstructed fixture.** The test imports a `FindingBase.sol` that is not in the gist or the report. `FindingBase.sol` here is assembled from the same researcher's published fixtures: the `PocBase` contract of gist `8c6e52b0…` (finding #97858) renamed, plus `_assertReleaseConfig()` from gist `5036463a…` (finding #98941). The test file itself is unmodified apart from the import path and the renames.

## Files

- `FindingBase.sol`
- `PocTest.sol`

Tests in `PocTest`: `test_queued_open_fill_or_void_after_price_public_A_favourableExercise_LPfundsLeaveToAttackerWallet`, `test_queued_open_fill_or_void_after_price_public_B_voidLever_vs_bindingControl_isolatesBugLoss`.

## Mechanism

An account can let a queued open fill or void it after its pinned fill price becomes public. See `../../reports/queued-open-fill-or-void-after-price-public.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/queued-open-fill-or-void-after-price-public.patch`:
`…_B_voidLever_vs_bindingControl_isolatesBugLoss` reverts with `CfdEngine__PendingOrdersExist()` — the claim can no longer be settled out from under a pending open; `…_A_favourableExercise_…` passes on both legs (it is the branch where the attacker does not use the lever).
