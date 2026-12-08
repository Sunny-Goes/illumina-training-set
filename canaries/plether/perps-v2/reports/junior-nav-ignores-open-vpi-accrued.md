# Junior NAV ignores open positions' signed vpiAccrued, letting a trader who is also an LP extract incumbent principal

- id: `junior-nav-ignores-open-vpi-accrued`
- finding: IMM-SC-CRITICAL-97591 (primary report #97591, @xylz)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/MarginClearinghouse.sol
- submission: https://reports.immunefi.com/plether/97591-sc-critical-housepool-prices-junior-entry-and-exit-with-open-positions-refundable-vpi-in-nav-so-a-trading-lp-takes-incumbent-junior-principal-each-cycle
- forge test in the submission: yes

## Description

Plether Perps prices Junior LP entry and exit from one terminal NAV snapshot, and its security specification
requires that "new LPs receive the same marked-liability discount borne by existing LPs and do not inherit
old trader obligations at a higher deposit NAV" (SECURITY.md#L859-L860). Opening a position carries a signed
VPI: a skew-increasing open pays a charge, a skew-reducing open receives a rebate, and a lifetime clamp
keeps an account's total VPI from going negative at close.

On open, the pool's share of a positive trade cost, which includes the VPI charge, is recorded as revenue
that has arrived in cash (CfdEngineSettlementSidecar.sol#L454-L464). A negative trade cost becomes
poolRebatePayoutAssets (CfdEnginePlanLib.sol#L333), paid out of pool cash
(CfdEngineSettlementSidecar.sol#L442-L444) while an equal reserve is locked in the trader's account
(CfdEngineSettlementSidecar.sol#L466-L477). buildReconcileSnapshot builds Junior NAV from physical
assets, trader claims and the terminal price delta (HousePoolAccountingLib.sol#L63-L71), and
getHousePoolInputSnapshot forwards terminalLpPriceDeltaAssets unchanged
(CfdEngineProtocolLens.sol#L70):

  uint256 terminalAssets = engineSnapshot.physicalAssets;
  uint256 terminalLiabilities = engineSnapshot.traderClaimBalanceAssets;
  int256 terminalDelta = engineSnapshot.terminalLpPriceDeltaAssets;
  if (terminalDelta >= 0) {
      terminalAssets += uint256(terminalDelta);
  } else {
      // This form also handles `type(int256).min` without negating it directly.
      terminalLiabilities += uint256(-(terminalDelta + 1)) + 1;
  }
At close, the clamp (CloseAccountingLib.sol#L112-L118) forces the full clawback of a paid rebate and lets
the close return up to the full prepaid charge.

However, neither input nets the signed vpiAccrued of open positions. NAV counts a prepaid charge as
earned and a paid rebate as lost, although the close that settles the position reverses both, and Junior
shares are minted and burned against that temporary NAV before the reversing close.

A user who is both a Junior LP and a trader deposits into the Junior vault, opens a position whose VPI
moves NAV in the chosen direction, activates or redeems shares at the mispriced NAV, then closes so the
clamp undoes the move. The attacker buys shares cheaply or exits rich, and Junior LPs who stay bear the
difference. No role, oracle movement or governance power is needed, but the attacker must place a
transient Junior deposit larger than the tranche itself, plus trading margin; the same capital is reused each
cycle and the code imposes no cap on the number of cycles. In the largest tested run on a 1M USDG Junior
tranche, incumbents lose 30,356.96 USDG, about 3%, while the attacker gains 23,926.19 USDG over about
15 hours; part of the incumbent loss also flows to treasury and keeper fees. A simple one-cycle variant
costs incumbents 708.65 USDG. At the widest oracle confidence the deployment accepts (10 bps), the exit-
premium form stops paying the attacker, while the depth-amplified form still yields 9,925.75 USDG against a
13,726.16 USDG incumbent loss. The loss is a permanent transfer out of standing Junior principal: direct
theft of user funds, whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. Deposit USDG into the Junior vault; the shares activate at the next LP epoch, priced from current NAV.

  2. Open a position whose VPI moves Junior NAV at once: a skew-increasing long prepays a charge that
      lifts NAV, or a skew-reducing short receives a rebate that lowers it.

  3. After the deposit cooldown, redeem Junior shares at the lifted NAV, or let the deposit activate at the
      lowered NAV.

  4. Close the position; the lifetime clamp refunds the charge from pool cash or claws the rebate back
      into NAV, reversing the move.

  5. Keep the share-price difference and repeat with the same capital; in the depth-amplified form, the
      deposit first raises depth for a larger long, then exits so later shorts earn oversized rebates.
