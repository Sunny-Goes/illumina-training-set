# Reference PoC — pool-cash-swing-voids-and-revives-pinned-open

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

- Finding: IMM-SC-CRITICAL-97858, primary report [#97858](https://reports.immunefi.com/plether/97858-sc-critical-owner-controlled-solvency-check-in-orderrouter-executeorder-lets-a-trader-void-and-revive-its-own-pending-open-leading-to-direct-theft-of-user-funds-from-lps) (@deltabear).
- Test source: https://gist.github.com/decies-centena-millia/8c6e52b099c2fa098ee5c266f5e7b59c (`LpSettlementCancelsOwnOpenPoC.t.sol`), extracted 2026-12-02.
- Fix: upstream PR #157, commit(s) `07f1bb7` `c57707e` `1e473c6` `d1013bc`; the patch touches 10 file(s) under
  `packages/perps/src`.

Mechanical changes from the submission: the test contract `LpSettlementCancelsOwnOpenPoC` is renamed `PocTest`
(the lab replays `forge test --match-contract PocTest`), tests are prefixed
`test_pool_cash_swing_voids_and_revives_pinned_open_`, and the fixture import points at the in-tree
`target/perps/test/perps/BasePerpTest.sol`.

The patch is the whole `src` diff of the four PR commits (10 files); PR #157 also names low finding #98039, which has no reference PoC here.

## Files

- `PocTest.sol`

Tests in `PocTest`: `test_pool_cash_swing_voids_and_revives_pinned_open_armedOpenIsKeeperProof_attackerWithdrawsLpFundsToWallet`.

## Mechanism

Owner-driven pool-cash swings void and revive a pinned open order, turning it into a free option against LPs. See `../../reports/pool-cash-swing-voids-and-revives-pinned-open.md` for Immunefi's description.

## Verified counterfactual (2026-12-02)

Unpatched at the snapshot every test in `PocTest` passes. With `fixes/pool-cash-swing-voids-and-revives-pinned-open.patch`:
the test reverts with `HousePool__NoLpEpochProgress()` — the attacker's LP settlement can no longer drain the cash reserved for the pending open.
