# Frozen-window Senior exit strands fee principal on the seed floor and pins Junior withdrawals through the covenant

- id: `frozen-window-senior-exit-strands-fee-principal`
- finding: IMM-SC-HIGH-97881 (primary report #97881, @deltabear)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/97881-sc-high-unredeemable-senior-seed-counted-by-the-junior-withdrawal-covenant-in-housepool-leads-to-temporary-freezing-of-funds-for-at-least-24-hours
- forge test in the submission: yes

## Description

Funded Junior redemptions from HousePool must preserve a covenant that keeps Junior backing active
senior exposure at the maxSeniorShareBps ratio (ACCOUNTING_SPEC.md#L442-L443), and while the oracle is
frozen LP redemptions stay open at a tranche-local exit surcharge (ACCOUNTING_SPEC.md#L282-L283). Each
tranche vault keeps a permanent seed position that cannot be redeemed below a fixed floor.

During oracleFrozen, _settlementFeeBps returns seniorFrozenLpFeeBps (25 bps) for Senior
(HousePool.sol#L1147-L1155), and senior principal falls only by the net funded assets (HousePool.sol#L857-
L860), so the surcharge stays in the tranche as principal. _update blocks seed transfers below
seedShareFloor, and _unlockedOwnerShares excludes the floor from redeemable shares
(TrancheVault.sol#L322-L324, TrancheVault.sol#L1630-L1636). _juniorSettlementCapacity passes the full
seniorPrincipal to juniorWithdrawalRatioCap (HousePool.sol#L1209-L1216), which holds back exposure *
(BPS - maxSeniorShareBps) / maxSeniorShareBps of Junior (HousePoolSeniorCapacityLib.sol#L87-L89).

However, when the last ordinary Senior holder exits in one frozen settlement, the surcharge remains as
principal held only by the seed, which can never redeem it, while the covenant still counts it as live senior
exposure that Junior must back. No privilege is needed: an ordinary weekend redemption and a keeper
settleLpEpoch suffice.

The last Junior LP cannot withdraw about a quarter of the stranded principal (about 12,508 USDG in a 20M
Senior exit, up to about 25,000 USDG at the 40M Senior cap) although the pool holds about five times that
in free cash, and about 50,049 USDG of Senior fee principal becomes unredeemable on the seed floor. The
freeze does not self-clear: raising maxSeniorShareBps waits on the 72-hour timelock, and without action the
coupon drains the trapped Junior into the seed over about four years (HousePool.sol#L1737-L1754). The
result is temporary freezing of funds for at least 24 hours.
