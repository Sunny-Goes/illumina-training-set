# Partial close netted against a trader claim strips the residual to one atom above maintenance, liquidatable next block

- id: `partial-close-netting-strips-residual-margin`
- finding: IMM-SC-CRITICAL-100087 (primary report #100087, @Web3Vinay)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/100087-sc-critical-a-partial-close-of-a-claim-backed-position-releases-pledge-down-to-maintenance-1-atom-so-any-keeper-can-liquidate-the-residual-in-the-next-block
- forge test in the submission: yes

## Description

Plether's accounting specification states that "a partial close still requires a healthy residual position"
(ACCOUNTING_SPEC.md#L1031-L1032). A voluntary withdrawal is held to a stricter buffer: the position must stay
healthy at the larger of the initial and the maintenance or FAD margin
(CfdEngineSettlementSidecar.sol#L326-L332). A trader claim, a deferred payout owed after an earlier cash
shortfall, counts as health collateral.

On a losing partial close, _planIsolatedCloseSettlement nets the closed slice's price loss against the
account's trader claim before it touches the pledge (CfdEnginePlanLib.sol#L916-L921), so most of the slice's
pro-rata pledge stays unconsumed. The planner sets that unconsumed pledge as unlockMarginAssets
(CfdEnginePlanLib.sol#L937), which is released to free settlement, and _limitCloseReleaseByHealth caps
the release only at one atom above maintenance:

  uint256 headroom = uint256(risk.equityAssets) - risk.maintenanceMarginAssets - 1;
  if (delta.unlockMarginAssets > headroom) {
      delta.unlockMarginAssets = headroom;
  }

Liquidation health, however, counts only pos.margin + traderClaimBalanceForAccount
(CfdEnginePlanLib.sol#L1456-L1463) and excludes the free settlement the close just released. Without a
claim, the pro-rata release preserves the equity-to-notional ratio and the cap never binds; with a claim, the
netting path drives the release to the cap and leaves the residual one atom above the line. One second of
carry in a live market, or the 2.5 bp liquidation confidence shift applied while the oracle is frozen
(PletherOracle.sol#L741-L742), then tips the residual under maintenance.

However healthy the account is before the close (5x maintenance in the demonstration), the residual
position becomes liquidatable in the next block at the same price, and any keeper can call
executeLiquidation. The trader cannot top up margin in time, because keepers execute closes
asynchronously. In the demonstration, a trader holding an 85,337 USDG claim and a 900,000-unit long with
60,000 USDG of margin closes half the position: the claim absorbs the closed loss (85,337 → 33,430
USDG) and the pledge is released from 56,980 to 34,883 USDG. The next-block liquidation costs the trader
563–684 USDG per event, about 1,000–1,250 USDG per 1M USDG of residual notional, split roughly
between the keeper and LPs with no LP bad debt. The claim in the demonstration comes from a deferred
close on a thin pool followed by owner recapitalizePool and clearDegradedMode. Once the liquidation
executes the loss is not recoverable, and it is direct theft of any user funds, whether at-rest or in-motion,
other than unclaimed yield.

## Proof of concept (steps)

1. The victim holds a trader claim of about 85,337 USDG, created by a deferred close on a thin pool
      followed by owner recapitalizePool and clearDegradedMode.

  2. The victim opens a 900,000-unit long (about 990k USDG notional) with 60,000 USDG margin; the
      price moves against it but leaves a 50 bp buffer, and a keeper liquidation attempt reverts.

  3. The victim commits a close of half the position, and a keeper executes it.

  4. The claim absorbs the closed loss (85,337 → 33,430 USDG) and the pledge is released from 56,980 to
      34,883 USDG, one atom above maintenance.

  5. In the next block, at the same live price with zero confidence or the same frozen mark, any keeper
      calls executeLiquidation and the residual is liquidated.
