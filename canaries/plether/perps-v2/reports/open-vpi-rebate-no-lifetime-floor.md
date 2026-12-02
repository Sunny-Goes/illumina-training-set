# Open-time VPI rebate has no lifetime floor, so a depth collapse drains a remaining junior LP's principal

- id: `open-vpi-rebate-no-lifetime-floor`
- finding: IMM-SC-CRITICAL-98035 (primary report #98035, @Omisanin0)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98035-sc-critical-unclamped-open-rebate-after-a-depth-collapse-takes-the-remaining-junior-s-usdc
- forge test in the submission: yes

## Description

Each trade in Plether Perps pays or receives a virtual price impact (VPI) charge that scales with skew and
inversely with pool depth D. To stop an actor from opening at high depth, shrinking the pool and collecting a
rebate larger than it paid, CloseAccountingLib.buildCloseState clamps every close so that a position's
lifetime VPI never goes negative (CloseAccountingLib.sol#L112-L118), and close-time rebates are paid only
up to free pool cash, with the remainder waived (CfdEnginePlanLib.sol#L973-L978).

The open path applies neither guard. OpenAccountingLib.tryBuildOpenState takes the VPI straight from
CfdMath.tryCalculateVPI and adds the execution fee:

  (valid, state.vpiAssets) = CfdMath.tryCalculateVPI(
      inputs.preSkewAssets, inputs.postSkewAssets, inputs.poolDepthAssets,
  inputs.riskParams.vpiFactor
  );
  if (!valid) {
      return (false, state, 0);
  }
  state.notionalAssets = addedEntryCostAssetAtoms;
  state.executionFeeAssets = (state.notionalAssets * inputs.executionFeeBps) / 10_000;
  state.tradeCostAssets = state.vpiAssets + int256(state.executionFeeAssets);

CfdEnginePlanLib copies a negative trade cost into poolRebatePayoutAssets (CfdEnginePlanLib.sol#L333)
and admits a skew-reducing open even when post-trade skew is above the maximum ratio
(CfdEnginePlanLib.sol#L473-L480). CfdEngineSettlementSidecar.executeOpen pays that amount through
HousePool.payOut (CfdEngineSettlementSidecar.sol#L442-L444), which transfers raw settlement token
without consulting free cash (HousePool.sol#L604-L613), and then locks it as the position's negative-VPI
reserve (CfdEngineSettlementSidecar.sol#L466-L470).

Because VPI scales with 1/D, however, an offsetting open placed after the depth provider has redeemed
receives a rebate computed on the shrunken curve, far above the VPI the pool collected. The clearinghouse
reserve holding that cash is not a pool asset, so _settleLpEpoch reconciles the missing cash as a loss
(HousePool.sol#L835), absorbLoss charges it to junior principal first
(HousePoolWaterfallAccountingLib.sol#L167-L175), and queued junior deposits are then priced on the
written-down principal (HousePool.sol#L913-L919). When the position closes, the lifetime clamp collects the
full accrual and consumeVpiRebateReserve returns the reserve to the pool as revenue
(MarginClearinghouse.sol#L883-L907), shared across the post-mint supply.

An actor that supplies most of the junior depth, opens a cap-priced short, redeems its junior stake, queues a
large junior deposit and then opens the offsetting long converts another junior LP's principal into revenue its
freshly minted shares capture. In the demonstrated run the victim junior LP receives about 975,450 USDC
against a 1,000,000 USDC deposit, a loss of about 24,549 USDC, while the actor nets about 22,354 USDC
across its wallets; the loss exceeds the VPI the pool actually collected, so it is not a refund of charges. A run
on the six release FX feeds and launch parameters leaves a 4,500,000 USDC victim deposit 8,651.824247
USDC short. The victim's shares are burned on redemption, the funds are not recoverable, and the result is
direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. The victim deposits 1,000,000 USDC and the attacker 9,000,000 USDC as junior LPs, making pool
      depth large.

  2. The attacker opens a short at the price cap, paying about 8,000.80 USDC of VPI into the deep pool.

  3. The attacker redeems its whole junior stake, collapsing depth from about 10M to 1M USDC, and
      queues a 10,000,000 USDC junior deposit for a later epoch.

  4. The attacker opens an offsetting skew-reducing long whose rebate of about 27,858 USDC is paid out
      in cash and locked as its negative-VPI reserve.

  5. The next epoch settlement books the missing cash as a junior loss, then mints the queued
      10,000,000 USDC deposit at the depressed price.

  6. The attacker closes the long flat at the cap, and the locked reserve returns to the pool as revenue.

  7. Both juniors redeem: the attacker's new shares capture most of that revenue, and the victim receives
      about 975,450 USDC.
