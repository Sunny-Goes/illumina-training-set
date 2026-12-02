# Reference PoC — execution-window-below-keeper-latency

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-99136, primary report [#99136](https://reports.immunefi.com/plether/99136-sc-critical-missing-minimum-execution-window-in-the-orderrouter-commit-check-turns-every-pinned-order-into-a-free-option-and-leads-to-direct-theft-of-lp-funds) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/206645fe13831cd4e3e2320e6c1768be (`ShortWindowStraddlePoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #148, commit(s) `199d20d`; the patch touches 6 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `ShortWindowStraddlePoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_execution_window_below_keeper_latency_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_execution_window_below_keeper_latency_root_shortWindowIsAcceptedAndLapsesToFreeCancel`, `test_execution_window_below_keeper_latency_path_expiryIsTerminalExpired_costAtMostBounty`, `test_execution_window_below_keeper_latency_latency_realExecutorCannotFillShortWindow`, `test_execution_window_below_keeper_latency_impact_maxStraddle_releaseMoves`, `test_execution_window_below_keeper_latency_impact_maxStraddle_realNfpMove`.

## Mechanism

Trader-set executionWindowSeconds below keeper latency lets the owner fill pinned orders only on favourable moves. See `../../reports/execution-window-below-keeper-latency.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/execution-window-below-keeper-latency.patch`:
all five tests revert with `OrderRouter__InvalidExecutionWindow()` — the short execution window is refused at commit.
