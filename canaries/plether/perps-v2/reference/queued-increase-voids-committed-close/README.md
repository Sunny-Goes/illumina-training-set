# Reference PoC — queued-increase-voids-committed-close

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99280, primary report [#99280](https://reports.immunefi.com/plether/99280-sc-critical-close-admission-in-orderliquidationbatchlogic-counts-the-account-s-pending-increases-so-an-owner-can-cancel-its-own-committed-close-after-the-pinned-price-prints-leading-to-direct-th) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/34bf22ba320a612c004fdd97617f019e (`CloseAdmissionPendingIncreasePoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #163, commit(s) `3e52aba` `2834705`; the patch touches 2 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `CloseAdmissionPendingIncreasePoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_queued_increase_voids_committed_close_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

The gist's companion file `CloseAdmissionSiblingFixPoC.t.sol` (dedup arguments against a sibling fix) is not included.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_queued_increase_voids_committed_close_root_closeAdmittedAgainstPendingIncrease`, `test_queued_increase_voids_committed_close_lever_ownerDecidesAfterPin`, `test_queued_increase_voids_committed_close_threshold_atRealPinConfidence`, `test_queued_increase_voids_committed_close_impact_nfpRelease`.

## Mechanism

Queued increase in close admission lets a trader void its own committed close after the pinned price is published. See `../../reports/queued-increase-voids-committed-close.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/queued-increase-voids-committed-close.patch`:
all four tests revert with `OrderRouter__SizeExceedsQueued()` — the close sized against a pending increase is refused at commit.
