# Junior maintenance-fee accrual overflows a pumped Junior share supply and permanently blocks all LP epoch settlement

- id: `junior-fee-accrual-overflow-blocks-epoch-settlement`
- finding: IMM-SC-CRITICAL-99075 (primary report #99075, @Web3Vinay)
- severity: critical
- impact: Permanent freezing of funds
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/99075-sc-critical-junior-maintenance-fee-overflows-accruedtotalsupply-once-junior-supply-is-near-2-256-so-every-settlelpepoch-reverts-forever-and-the-owner-cannot-turn-the-fee-off
- forge test in the submission: yes

## Description

Every Senior and Junior deposit and redemption clears through HousePool.settleLpEpoch, so LP capital can
only enter or leave the pool while that call succeeds. The Junior TrancheVault can charge a maintenance
fee by minting Junior shares to a fee recipient every hour; the rate is 0 at deployment (DEPLOYMENT.md#L152)
and owner-settable up to 10,000 bps through a 72-hour timelock (TrancheVault.sol#L40).

The vault reports Junior supply as raw supply plus fee shares accrued but not yet minted:

  function accruedTotalSupply() public view returns (uint256 rawAndPendingSupply) {
      rawAndPendingSupply = totalSupply();
      if (!IS_SENIOR) {
          rawAndPendingSupply += pendingMaintenanceFeeShares();
      }
  }

_settleLpEpoch calls _reconcile (HousePool.sol#L835), which reads _juniorShareSupply()
(HousePool.sol#L1815) and through it accruedTotalSupply() (HousePool.sol#L1713-L1718), before any frozen-
oracle deferral. The fee checkpoint mints the accrued shares through super._update
(TrancheVault.sol#L437-L442), and every Junior mint or burn checkpoints first (TrancheVault.sol#L319-
L321).

However, neither the checked addition nor the fee mint is bounded by the headroom left below
type(uint256).max. Fee shares scale with raw supply and grow every hour, so once Junior supply sits close
to 2^256, a few hours of any nonzero fee make the read panic with 0x11. The owner cannot switch the fee
off: finalizeMaintenanceFeeConfig checkpoints the old nonzero rate before applying the new one
(TrancheVault.sol#L387-L391), and that mint overflows the same way. Supply cannot shrink either, because
every burn checkpoints first. The vault addresses are set once (HousePool.sol#L272-L297) and
assignUnassignedAssets reconciles first (HousePool.sol#L671), so no in-protocol recovery path exists.

The trigger requires Junior supply pumped near 2^256 while Junior NAV sits at dust. After a trading loss
leaves Junior NAV at dust with Senior at its high-water mark, an actor runs 14 permissionless deposit, settle
and claim cycles over 42 hours for 268.93 USDG, paid to Senior as coupon, and lifts Junior supply to about
99.98% of 2^256. With a 1,000 bps Junior fee enabled after the pump, the accrued-supply read reverts 19
hours later, and all 168 hourly settlement attempts over the following week revert, 48 of them in the oracle-
frozen weekend window. No Senior or Junior deposit or redemption settles again, and Senior totalAssets()
also reverts. The demonstration traps 751,316.53 USDG of Senior principal, and the exposure extends to the
Senior cap, including Senior LPs with no Junior exposure. Trading continues, and the actor gains nothing.
The outcome is permanent freezing of funds.

## Proof of concept (steps)

1. An honest trader loss leaves Junior NAV at dust (above zero) with Senior at its high-water mark.

  2. The attacker runs 14 permissionless deposit, settle and claim cycles at dust NAV, pumping Junior
      supply to about 99.98% of 2^256 for 268.93 USDG.

  3. The owner has, or later enables, a nonzero Junior fee; the run sets 1,000 bps through the 72-hour
      timelock after the pump.

  4. After 19 hours the pending fee pushes raw plus pending supply past 2^256, and the Junior accrued-
      supply read reverts.

  5. Every later settlement reverts (168 of 168 hourly attempts over a week, 48 in the weekend window), so
      the Senior redemption is never funded.

  6. The owner proposes a fee of 0, but finalizing reverts with Panic(0x11) because it first mints the old
      fee.
