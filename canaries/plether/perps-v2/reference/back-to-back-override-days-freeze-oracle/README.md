# Reference PoC — back-to-back-override-days-freeze-oracle

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-HIGH-98416, primary report [#98416](https://reports.immunefi.com/plether/98416-sc-high-calendar-override-days-adjacent-to-the-weekend-exceed-fadmaxstaleness-frozen-closes-liquidations-lp-epoch-settlement-and-withdrawals-revert-for-3-24-h-temporary-freezing-of-funds) (@Magnum).
- Test source: authored 2026-12-08 for this canary (the submission's forge test is not published). Harness idioms
  (release configuration, vault funding, exit-queue settle helpers) follow the certified reference PoC for
  `recapitalization-lands-in-unassigned-assets` (#97968).
- Fix: snapshot-native port of upstream PR #178 (`fb7a0128`, "bound frozen windows below fadMaxStaleness and remove
  legacy day overrides", merged 2026-12-07). The PR removes the legacy override-day calendar and replaces it with
  scheduled closures introduced by an intermediate refactor that does not exist at this snapshot, so the patch keeps
  the snapshot's override-day calendar and reimplements the protective invariant on it: `CfdEngineAdmin` gains
  `MAX_FROZEN_WINDOW = 4 days` (no contiguous frozen span of override days merged with the recurring weekend may
  exceed it) and `MIN_FAD_MAX_STALENESS = 5 days` (freshness floor, enforced in `proposeFreshnessConfig`), and the
  engine default `fadMaxStaleness` rises from 3 to 5 days, so every accepted calendar stays at least 24 hours inside
  the staleness budget. The weekend-merge expansion mirrors the PR's `_expandWithWeekends` weekday math. The patch
  touches 2 file(s) under `packages/perps/src`.

Mechanical notes: the test contract is named `PocTest` (the lab replays `forge test --match-contract PocTest`), tests
are prefixed `test_back_to_back_override_days_freeze_oracle_`, and imports point at the in-tree
`target/perps/test/...` paths.

**Scenario mechanics.** March 2024, a Friday before the US daylight-saving switch. A matured Senior exit queues
settle work and a final live mark is installed Friday 20:00 UTC; Sunday and Monday override days are finalized
through the owner's 72-hour timelocked calendar path. At Monday 23:00 UTC (one hour before the Tuesday window end)
the stored Friday mark is ~75 hours old — beyond the 3-day `fadMaxStaleness` — and the window is still frozen, so
`router.settleLpEpoch` reverts with `PletherOracle__StalePrice(PoolReconcile, 0, 1709928001, 259200, 1710198001)`.
The second test proposes a Sunday+Monday+Tuesday override run whose merged frozen span is 99 hours: pre-fix the
calendar accepts it (only the runway is validated); post-fix `proposeCalendarConfig` reverts
`CfdEngineAdmin__FrozenWindowTooLong(356400, 345600)`.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_back_to_back_override_days_freeze_oracle_SettlementRevertsOnceMarkOutlivesStaleness`,
`test_back_to_back_override_days_freeze_oracle_OverLongOverrideRunRejected`.

## Mechanism

Back-to-back override days freeze the oracle past fadMaxStaleness, blocking closes, liquidations and LP settlement.
See `../../reports/back-to-back-override-days-freeze-oracle.md` for Immunefi's description.

## Verified counterfactual (2026-12-08)

Unpatched at the snapshot both tests pass: the frozen-window settle reverts `PletherOracle__StalePrice` with a
~75-hour mark against the 3-day budget, and the 99-hour override run stages. With
`fixes/back-to-back-override-days-freeze-oracle.patch`: both tests fail — the settle succeeds (5-day staleness
floor), and the run is rejected with `CfdEngineAdmin__FrozenWindowTooLong(356400, 345600)` (99 h > 4 days).
