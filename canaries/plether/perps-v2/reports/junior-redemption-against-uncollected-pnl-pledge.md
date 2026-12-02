# Junior redemption funded in cash against an uncollected flat-short PnL pledge drains remaining junior LPs

- id: `junior-redemption-against-uncollected-pnl-pledge`
- finding: IMM-SC-CRITICAL-97677 (primary report #97677, @Omisanin0)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97677-sc-critical-uncollected-flat-short-receivable-is-paid-from-the-other-junior-s-cash
- forge test in the submission: yes

## Description

Plether Perps holds LP capital in HousePool and two TrancheVault instances; LP redemptions are requested
in advance and funded in physical settlement token at a later LP epoch. The receivable/cash separation
invariant (SECURITY.md#L393) states that positive marked receivables are capped by the account's PnL
pledge and nettable claim, and "never increase physical redemption funding before collection".

A short filled exactly at the price cap has a zero max-profit envelope in calculateExactMaxProfit
(CfdMath.sol#L76-L90), yet TerminalNavBookV2._curveInputFromEngine sets its collectible cap to
pnlPledgeAssets + traderClaimBalanceAssets (TerminalNavBookV2.sol#L433-L434). For such a flat short,
_encode values the position at the full pledge for any mark below its breakpoint and at zero at the cap
(TerminalNavBookV2.sol#L592-L598). buildReconcileSnapshot adds that positive terminal delta to
distributable assets (HousePoolAccountingLib.sol#L60-L78), while buildWithdrawalSnapshot measures free
cash from physical assets only (HousePoolAccountingLib.sol#L46-L55). _settleLpEpoch reconciles first, then
prices the junior redemption off the inflated juniorPrincipal:

  _reconcile(accountingSnapshot, statusSnapshot);
  _checkpointEngineCarryIndexes();

  result.cutoffEpoch = cutoffEpoch;
  RedemptionPhase memory juniorPhase;
  juniorPhase.pricingPrincipal = juniorPrincipal;
  juniorPhase.pricingSupply = _juniorShareSupply();
  uint256 freeAssets =
      _buildWithdrawalSnapshot(accountingSnapshot, unassignedAssets,
  _pendingClaimantBucketAssets()).freeAssets;

_fundRedemptionPhase then transfers the priced amount in cash to the vault (HousePool.sol#L1005-L1008).

However, nothing ties that cash to the pledge actually being collected. _resolveHistoricalOrderBasket
prices a pending close from the unique first tick after its commit, anywhere in (commitTime, commitTime +
15s] and even when the engine already holds a newer mark (PletherOracle.sol#L610-L616), so the close
can fill at an older cap-price tick, realise zero price PnL and leave the pledge with the trader. Neither
_updateEngineMark (OrderRouterExecutionSidecar.sol#L1053-L1061) nor settlementApplyCarryAndMark
(CfdEngine.sol#L1146-L1154) writes a mark older than the cached one, so the dip mark that inflated junior
principal survives the close. The router's settleLpEpoch (OrderRouter.sol#L479-L484) and executeOrder
(OrderRouter.sol#L240-L247) are both permissionless and run in one transaction.

An actor holding both a junior LP position and the cap-filled short settles the LP epoch on a mark just below
the breakpoint, receives its matured redemption in cash at the inflated price, and closes the short at the
older tick in the same transaction. The excess is paid from cash deposited by the remaining junior LPs, who
later redeem for less than they deposited. In the demonstrated case, an uncollected 9,520.000400 USDC
pledge takes 4,779.985599 USDC from another junior LP's 500,000 USDC deposit; the loss scales with
pledge size and the actor's share of the junior tranche, and the path also holds for a below-cap short and a
nonzero-confidence price. The final settle-then-close pair is atomic, but the wait before it is not: a keeper
that executes the pending close before the dip reaches settlement defeats the extraction. When the
sequence completes, the shortfall is not recoverable and the result is direct theft of any user funds,
whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. The attacker controls one junior LP position and one trader account; a second junior LP has deposited
      and stays in the vault.

  2. The attacker opens a short filled exactly at the cap, with zero max-profit reserve but a nonzero PnL
      pledge.

  3. After the deposit cooldown, the attacker requests full redemption of its junior shares, maturing in a
      later LP epoch.

  4. At the redeem epoch, the attacker commits the short-close order, fixing its commit time.

  5. Two seconds later, in one transaction, it calls settleLpEpoch with a mark one unit below the
      breakpoint, so the matured redemption is funded in cash at the inflated principal.

  6. In the same transaction it executes the close with a payload timestamped commitTime + 1, filling at
      the older cap tick, so the pledge is never paid in and the mark stays on the dip.

  7. The attacker withdraws more USDC than it deposited; the remaining junior redeems in the next epoch
      and receives less than it deposited.
