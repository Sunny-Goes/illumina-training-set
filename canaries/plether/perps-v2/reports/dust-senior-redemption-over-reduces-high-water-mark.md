# Dust-principal Senior redemption removes more of the high-water mark than the share of tokens redeemed

- id: `dust-senior-redemption-over-reduces-high-water-mark`
- finding: IMM-SC-LOW-98961 (primary report #98961, @Nyko)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98961-sc-low-senior-redemption-at-a-few-atoms-of-senior-principal-removes-more-high-water-mark-than-the-redeemed-share-an-exit-of-half-the-shares-cancels-2-3-of-the-recovery-protection-99-903-usdg-bey
- forge test in the submission: yes

## Description

scaleSeniorOnWithdraw is meant to remove the same economic fraction of the Senior high-water mark as of
principal, and subtracts floor(H * fundedAssets / P) from it (HousePoolWaterfallAccountingLib.sol#L119-
L131), where fundedAssets comes from a quote with virtual asset and share offsets
(HousePoolRedemptionMathLib.sol#L45-L46).

At dust principal, however, the +1 virtual asset dominates: with Senior principal at 3 atoms and the high-
water mark intact after losses, redeeming 50.01% of shares funds 2 atoms and removes two-thirds of the
high-water mark instead of about half.

The redeemer gains nothing, but the remaining Senior holders lose recovery protection beyond their pro-
rata share, about 99,903 USDG in the demonstrated case, which becomes unassigned when the owner later
recapitalizes. The precondition, both tranches wiped to a few atoms with no open position, is rare. The
promised recovery is not delivered, but no value leaves the pool.
