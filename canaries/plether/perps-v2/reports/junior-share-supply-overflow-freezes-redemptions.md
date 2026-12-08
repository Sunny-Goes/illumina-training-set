# Coupon-drained Junior principal lets repeated deposits push share supply into the VIRTUAL_SHARES overflow band, freezing redemptions

- id: `junior-share-supply-overflow-freezes-redemptions`
- finding: IMM-SC-CRITICAL-98172 (primary report #98172, @Ailenia)
- severity: critical
- impact: Permanent freezing of funds
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/98172-sc-critical-unbounded-junior-share-amplification-reaches-terminal-supply-and-permanently-freezes-lp-funds
- forge test in the submission: yes

## Description

TrancheVault handles pending LP deposits and funded withdrawals, one instance per tranche. Its share and
asset conversions add a fixed virtual offset, VIRTUAL_SHARES = 1000 (TrancheVault.sol#L36), for inflation
protection, and every Junior redemption request is quoted through estimateRedeemAssets
(TrancheVault.sol#L1385-L1390). The Senior coupon, shipped at 8%, is paid out of Junior principal.

_convertToSharesUsingAssets and _convertToAssetsUsingAssets both compute with accruedTotalSupply()
+ VIRTUAL_SHARES (TrancheVault.sol#L1853-L1867), and deposits are priced the same way in
quoteDepositFromState (TrancheVault.sol#L1403-L1410):

  function _convertToAssetsUsingAssets(
      uint256 shares,
      uint256 totalAssets_,
      Math.Rounding rounding
  ) internal view returns (uint256) {
      return Math.mulDiv(shares, totalAssets_ + 1, accruedTotalSupply() + VIRTUAL_SHARES,
  rounding);
  }

The coupon moves value to Senior by lowering juniorPrincipal
(HousePoolWaterfallAccountingLib.sol#L65-L91) and burns no Junior shares. requestRedeem and
requestRedeemFromClaimableDeposit both call _requireMinimumRedeemSize, which calls
estimateRedeemAssets before anything else (TrancheVault.sol#L1611-L1617).

However, no conversion checks that accruedTotalSupply() leaves headroom below type(uint256).max for
the 1,000-share addend. With Junior principal near zero and supply unchanged, a small deposit mints
roughly the whole existing supply, so supply compounds each cycle; once raw supply lands in the last 1,000
values below the maximum, every conversion reverts with Panic(0x11).

An attacker runs about 30 cycles, each restoring a little Junior principal through a 1-basis-point mark move,
letting the coupon consume it and depositing 10 USDG against the stale supply. Precise tuning of ordinary
share and USDG amounts, with no manipulated oracle price, then leaves raw supply at type(uint256).max −
826 when a victim's deposit finalizes. The victim holds positive shares, but estimateRedeemAssets and
requestRedeem revert, and still revert a year later. No owner burn, rescue or supply-reset function exists, and
the only remaining burn, on the attacker's terminal deposit claim, removes one dust share and leaves supply
about 173 atoms short of headroom. The precondition is Junior principal fully consumed by the coupon,
reachable through 12 permissionless 90-day settlements (about 2.96 years at 8%). The frozen victim deposit
is 6,692.710631 USDG, or 2,207.692064 USDG in a lower-capital run, for an irreversible attacker cost of
about 37.54 USDG plus temporarily tied-up working capital. Once supply is terminal, all Junior LP funds in
the vault become unwithdrawable through any public, governance or owner path: permanent freezing of
funds.

## Proof of concept (steps)

1. Precondition: the Senior coupon has consumed Junior principal over 12 permissionless 90-day
      settlements while Junior share supply is unchanged.

  2. Run about 30 cycles: a close across a 1-basis-point mark move restores a little principal, the coupon
      consumes it, and a 10 USDG deposit mints against the full stale supply.

  3. In the final epoch, request the last 10 USDG deposit together with a maximum Senior redemption,
      creating room for a small tuning redemption.

  4. Move a computed share slice to a helper whose full-balance redemption burns a large share amount
      for one USDG atom, positioning raw supply.

  5. Let a victim's 6,692.710631 USDG deposit queue, then append exactly 1.000000 USDG so the epoch
      finalizes with raw supply at type(uint256).max − 826.

  6. The victim's estimateRedeemAssets and requestRedeem revert with Panic(0x11), and still revert after one
      year.
