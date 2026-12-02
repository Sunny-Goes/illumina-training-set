# Committed but unexecuted opens add no LP liability, so a Junior LP redeems ahead of a known-profitable fill

- id: `committed-opens-add-no-lp-liability`
- finding: IMM-SC-CRITICAL-99589 (primary report #99589, @andro)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/99589-sc-critical-pending-historical-open-lets-a-junior-lp-exit-before-its-already-fixed-trader-liability
- forge test in the submission: yes

## Description

HousePool funds LP redemptions at epoch settlement, and the security specification states that "LP entry
and exit pricing consume the same authenticated terminal snapshot" (SECURITY.md#L851). A committed order
executes at the unique historical Pyth tick after its commit, even when the engine already holds a newer
mark.

terminalNavSnapshot derives hasOpenPositions from total open interest and computes the LP price delta
only when it is nonzero (TerminalNavBookV2.sol#L222-L230):

  snapshot.hasOpenPositions = totalOpenInterest != 0;
  uint256 markPrice = engine.lastMarkPrice();
  uint64 markTime = engine.lastMarkTime();
  if (markPrice > CAP_PRICE || (snapshot.hasOpenPositions && (markPrice == 0 || markTime == 0))) {
      revert ICfdEngineTypes.CfdEngine__InvalidTerminalNavBook();
  }
  if (snapshot.hasOpenPositions) {
      snapshot.terminalLpPriceDeltaAssets = _terminalLpPriceDeltaAssetAtoms(uint32(markPrice));
  }

_settleLpEpoch reconciles from that snapshot and then funds matured Junior redemptions
(HousePool.sol#L824-L888). The oracle keeps the parsed post-commit basket as the execution price even
when storage holds newer prices (PletherOracle.sol#L610-L628), and _applyOpen accepts a historical fill
that predates the cached mark, leaving the newer mark in place (CfdEngine.sol#L1286-L1303). Committed
margin is trader custody, not a reservation against pool liability.

However, a committed but unexecuted open contributes nothing to the snapshot, and nothing blocks LP
settlement while that order is pending. Once the fill price and a newer, profitable mark are both public, the
trade's cost to LPs is already fixed but NAV does not yet show it.

An attacker holding Junior shares with a matured redemption, and a trader account, commits an open and
waits until its post-commit tick and a newer favorable mark are both available. It pushes that mark with the
permissionless updateMarkPrice, settles the LP epoch and claims the redemption against a NAV that values
the trader as flat, so the exiting shares leave at full value. It then executes the open at the older price and
closes it at the current one, so only the LPs who stayed pay the trader's profit. All calls are permissionless
and fit in one transaction. In the PoC, a 10% Junior exit facing a 20,000 USDG trader profit receives 2,000
USDG more than under the reverse ordering, and the pool's USDG custody falls by the same 2,000 USDG.
Remaining LPs lose value equal to the exiting cohort's share of the pending trade's profit, and the transfer is
final once the redemption is claimed: direct theft of user funds, whether at-rest or in-motion, other than
unclaimed yield.

## Proof of concept (steps)

1. Request redemption of 10% of an incumbent Junior position and wait for it to mature.

  2. From the trader account, deposit 30,000 USDG and commit a 100,000-size LONG with 20,000
      USDG margin.

  3. Pyth publishes the post-commit execution tick at 1.00, and a newer mark of 0.80, profitable for the
      LONG, becomes available.

  4. Call updateMarkPrice to set the engine mark to 0.80 while the trader is still flat.

  5. Settle the LP epoch and claim the Junior redemption against a NAV with no liability for the pending
      open.

  6. Execute the open with the 1.00 historical data; the engine keeps the 0.80 mark, creating a −20,000
      USDG LP terminal delta.

  7. Close at 0.80, realizing the 20,000 USDG profit against the remaining LPs; the redeemer has received
      2,000 USDG more.
