# Liquidation cleanup of a thin same-side position cancels a price-pinned open, turning it into a free option against LPs

- id: `liquidation-cleanup-cancels-price-pinned-open`
- finding: IMM-SC-CRITICAL-98941 (primary report #98941, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98941-sc-critical-liquidation-cleanup-refunds-a-pending-open-in-orderrouter-so-an-owner-cancels-its-own-pinned-open-for-free-and-takes-lp-funds
- forge test in the submission: yes

## Description

An open order's fill price is pinned to the first Pyth update after its commit (PletherOracle.sol#L610-L614),
so the executor cannot choose the price. The security specification states that "binding order semantics and
the lack of a user cancellation path prevent traders from turning queued intents into free options"
(SECURITY.md#L658-L659).

executeLiquidation has no caller restriction (OrderRouter.sol#L493-L500), so an account can liquidate itself.
The exact-price health test passes only the position margin and the account's trader claim into
buildExactPriceRiskState (CfdEnginePlanLib.sol#L1453-L1463):

  delta.riskState = PositionRiskAccountingLib.buildExactPriceRiskState(
      pos,
      snap.positionEntryCostAssetAtoms,
      price,
      snap.capPrice,
      pos.margin + snap.traderClaimBalanceForAccount,
      maintMarginBps
  );

The liquidation handler forfeits the account's order bounties and, after liquidatePosition, calls
_clearLiquidatedAccountOrders (OrderLiquidationHandler.sol#L60-L72), which releases every pending
order's reservation and fails the order as AccountLiquidated (OrderLiquidationHandler.sol#L118-L120); only
the order bounty, at most 0.20 USDG, is forfeited.

However, a pending open's committed margin is not part of the health test, so a tiny same-side "canary"
position stays liquidatable at the same thin threshold however much margin the open has committed, and
its liquidation refunds that margin. Liquidation cleanup thus becomes a cancellation path that the trader
triggers after seeing the price.

The trader holds a LONG canary of about 1,100 USDG with a cushion of about 10 bp and commits a
2,000,000 USDG LONG open with 40,000 USDG margin. Once the pinned tick prints, a favorable move lets
the trader fill the open at the stale pinned price and close at the better current price. An adverse move
beyond 10 bp lets the trader, or any keeper, liquidate the canary, which fails the open and returns its 40,000
USDG margin, leaving the account flat for about 3.52 USDG. The trader keeps only winning trades, and the
losses it avoids land on LPs. Over five rounds on a 10,000,000 USDG pool, the attacker withdraws a net
8,374.65 USDG and the victim LP's Junior loses 9,977.92 USDG, or 21,010.53 USDG against honest trading.
The cancelling branch needs a move beyond the canary's cushion after the pinned tick prints and before a
keeper fills the open. The losses are realized and withdrawn, with no recovery mechanism: direct theft of
user funds, whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. Fund a contract trading account with USDG and open a LONG canary of about 1,100 USDG at
      minimum margin, a cushion of about 10 bp.

  2. Commit a same-side LONG open of 2,000,000 USDG notional with 40,000 USDG margin, pinned to
      the next tick.

  3. After the pinned tick prints, observe the subsequent price move.

  4. On a favorable move, execute the open at the stale pinned price and close at the better current price.

  5. On an adverse move beyond 10 bp, call executeLiquidation on the own account to liquidate the
      canary.

  6. Cleanup fails the open as AccountLiquidated and refunds its 40,000 USDG margin, leaving the
      account flat for about 3.52 USDG.

  7. Repeat over five rounds and withdraw: the attacker nets 8,374.65 USDG while the LP's Junior loses
      9,977.92 USDG.
