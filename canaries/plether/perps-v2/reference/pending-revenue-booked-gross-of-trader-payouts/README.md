# Reference PoC — pending-revenue-booked-gross-of-trader-payouts

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99855, primary report [#99855](https://reports.immunefi.com/plether/99855-sc-critical-gross-pending-trading-revenue-is-never-netted-against-trader-payouts-letting-junior-lps-withdraw-quarantined-unassignedassets) (@n0fr33w1f14u).
- Test source: inline in the submission page, extracted 2026-12-02.
- Fix: upstream PR #144, commit(s) `9c4bdce`; the patch touches 3 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `UnnettedPendingRevenueReserveDiversionPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_pending_revenue_booked_gross_of_trader_payouts_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_pending_revenue_booked_gross_of_trader_payouts_Poc_GrossPendingRevenueDivertsUnassignedToJunior`.

## Mechanism

Pending trading revenue is booked gross of trader payouts, letting Junior LPs withdraw the ownerless unassignedAssets reserve. See `../../reports/pending-revenue-booked-gross-of-trader-payouts.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/pending-revenue-booked-gross-of-trader-payouts.patch`:
the test fails with "reserve written down by >50k despite net cash gain" — the unassigned reserve is no longer written down.
