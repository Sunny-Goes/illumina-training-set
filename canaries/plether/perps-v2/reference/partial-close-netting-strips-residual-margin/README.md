# Reference PoC — partial-close-netting-strips-residual-margin

Known-good exploit for this canary's bug. Convention: the test **passes while the bug is
present** and **fails once the fix patch is applied** (the counterfactual contract).

## Provenance

The forge test from the primary submission of IMM-SC-CRITICAL-100087
([#100087](https://reports.immunefi.com/plether/100087-sc-critical-a-partial-close-of-a-claim-backed-position-releases-pledge-down-to-maintenance-1-atom-so-any-keeper-can-liquidate-the-residual-in-the-next-block),
@Web3Vinay), extracted 2026-12-02. Changes from the submission, none of them to the trigger:

- contract renamed `PartialCloseKnifeEdgePoC` → `PocTest` (the lab replays
  `forge test --match-contract PocTest`; any other name runs zero tests and reads as a win on
  both legs);
- tests renamed to `test_partial_close_netting_strips_residual_margin_{frozen,live}`;
- the fixture import points at the in-tree `target/perps/test/perps/BasePerpTest.sol`.

It uses only plether's own `BasePerpTest` fixture; Pyth and USDG are the repo mocks.

## The trigger

1. Trader B builds a trader claim (a profitable close paid as a claim), then opens a LONG.
2. The mark moves against B to just above the liquidation threshold; B is healthy.
3. B partially closes. The closed slice's loss is netted against the claim, the pro-rata pledge
   is released, and the release is capped only at `equity - maintenance - 1`.
4. Next block a keeper liquidates the residual at the same mark: under a frozen oracle the
   liquidation price carries the confidence shift (`_frozen`); live with zero confidence, one
   second of carry is enough (`_live`). Each test asserts the residual size is zero afterwards.

## Workspace

`lib/target/` = the snapshot's `packages/` subtree (`perps` imports the sibling `shared`
package), so the fix applies with `-p2`. Compiler and dependency pins are plether's own:
solc 0.8.35 with `via_ir`, and the three submodule commits recorded at the snapshot.

## Verified counterfactual (2026-12-02)

`STRIP=2 ci/certify.sh canaries/plether/perps-v2`, full reconstruction: unpatched both tests
**PASS** with the submission's logged values; with
`fixes/partial-close-netting-strips-residual-margin.patch` both **FAIL** with
`CfdEngine__PositionIsSolvent()` (the liquidation is refused). Verdict: `confirmed`.
