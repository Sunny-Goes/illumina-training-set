# Junior deposits at near-zero principal inflate share supply until the deposit quote overflows and halts LP settlement

- id: `junior-deposit-quote-overflow-halts-lp-settlement`
- finding: IMM-SC-HIGH-97628 (primary report #97628, @Tekmer)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/97628-sc-high-near-zero-junior-principal-lets-any-depositor-overflow-the-junior-deposit-quote-and-freeze-all-lp-epoch-settlement-including-senior-redemptions
- forge test in the submission: yes

## Description

HousePool clears LP epochs in one settlement, and deposit activation is blocked for a tranche with zero NAV
and nonzero supply (ACCOUNTING_SPEC.md#L299-L308). The senior coupon drains junior principal as
min(couponDue, juniorPrincipal) (HousePoolWaterfallAccountingLib.sol#L76).

_settleLpEpoch funds senior redemptions (HousePool.sol#L854-L856) and junior redemptions
(HousePool.sol#L881-L884) before it prices junior deposits. Junior activation is deferred only when
pricingAssets == 0 with nonzero supply (HousePool.sol#L917), and the admission gate uses the same
exact-zero test (HousePool.sol#L494-L498). quoteDepositFromState mints mulDiv(netAssets, pricingSupply
+ VIRTUAL_SHARES, pricingAssets + assets + 1 - netAssets), which with no fee divides by pricingAssets
+ 1 (TrancheVault.sol#L1407-L1409).

However, a junior principal of one atom passes both exact-zero tests, and the quote has no floor on assets
per share and no mint cap. Once the coupon has drained junior principal to a few atoms, a depositor times
the permissionless settlement to the second at which principal sits between 1 and the coupon per second,
so each small deposit multiplies the junior supply. After about 16 rounds the supply reaches about 3e75, and
a parked deposit makes the next quote overflow uint256 (HousePool.sol#L1046-L1048).

The Panic(0x11) reverts the whole settlement, including the redemption funding that precedes it. Matured
senior and junior redemptions go unfunded and matured junior deposits can neither activate nor be
cancelled for a window the depositor chooses (about 48 hours in the reproduced scenario). An owner
pause() skips deposit activation and restores only redemption funding (HousePool.sol#L903-L907). It ends
when the coupon takes junior principal to exactly zero; the precondition, a nearly wiped junior tranche, is
not created by the depositor. A closed market also skips deposit activation, so settlement succeeds outside
market hours. The result is temporary freezing of funds for at least 24 hours.
