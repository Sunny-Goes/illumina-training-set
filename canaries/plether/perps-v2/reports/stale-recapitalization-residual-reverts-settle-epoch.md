# Stale pendingRecapitalizationAssets residual zeroes LP free assets and makes every settleLpEpoch revert

- id: `stale-recapitalization-residual-reverts-settle-epoch`
- finding: IMM-SC-HIGH-97760 (primary report #97760, @Web3Vinay)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/97760-sc-high-a-leftover-pendingrecapitalizationassets-residual-reserves-lp-free-cash-and-makes-settlelpepoch-revert-every-time-so-lp-exits-stay-frozen-after-an-honest-recapitalization
- forge test in the submission: yes

## Description

After a drawdown latches degraded mode, the documented recovery is to recapitalize the pool and clear
degraded mode once raw solvency is restored (SECURITY.md#L1505-L1511). LP exits then resume through
settleLpEpoch, which funds redemptions from the pool's free cash.

CfdEngine.recapitalizePool routes the full top-up to recordClaimantInflow (CfdEngine.sol#L649-L651),
which queues all of it in pendingRecapitalizationAssets (HousePool.sol#L1794-L1799). _reconcile settles
only the part capped by current distributable equity through capClaimantBuckets (HousePool.sol#L1829-
L1834) and leaves the rest in the bucket. _settleLpEpoch reserves that residual out of free assets and sets
the senior budget to _min(freeAssets, seniorPrincipal) (HousePool.sol#L842-L848, HousePool.sol#L1727-
L1735). A pass that advances no queue item reverts with HousePool__NoLpEpochProgress
(HousePool.sol#L1183-L1184).

However, trader payouts lower pool cash but never decrement pendingRecapitalizationAssets, so the
reservation outlives the cash that backed it. Once the winning trader closes and withdraws, the residual
reaches twice the remaining LP equity on a flat book and free assets fall to zero. Every settlement then
makes no progress and reverts, rolling back the in-call reconcile that was the only path able to shrink the
bucket; the vault-only reconcile() (HousePool.sol#L1471-L1473) has no caller in packages/perps/src.

All remaining LP equity (13,603.85 USDG in the reproduced scenario) stays frozen, with redemptions and
deposit activation blocked; 168 of 168 hourly settlement attempts reverted. No permissionless or time-
based unlock exists: recovery requires an owner cash donation (about 15,010.50 USDG) followed by
accountExcess (HousePool.sol#L571-L579), or the 72-hour timelocked configuration path. Trader backing is
unaffected and no value is destroyed. The result is temporary freezing of funds for at least 24 hours.
