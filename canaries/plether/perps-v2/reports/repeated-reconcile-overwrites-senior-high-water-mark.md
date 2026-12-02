# Repeated reconcile after a partial recapitalization overwrites the senior high-water mark and diverts Senior recovery to Junior

- id: `repeated-reconcile-overwrites-senior-high-water-mark`
- finding: IMM-SC-HIGH-97844 (primary report #97844, @TaiChi_Audit_Group)
- severity: high
- impact: Theft of unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97844-sc-high-repeated-capped-recapitalization-erases-senior-s-recovery-watermark
- forge test in the submission: yes

## Description

seniorHighWaterMark records the Senior entitlement that future revenue must restore after a loss, and
reconciliation reserves pending recapitalization and revenue buckets out of equity so the same inflow is not
counted twice (ACCOUNTING_SPEC.md#L331-L340). After both tranches are wiped, a recapitalization sets the
mark to the full recapitalization target (HousePoolPendingPreviewLib.sol#L103-L110).

_reconcile caps the pending recapitalization bucket to current distributable equity, reserves the capped
amount before re-pricing the waterfall, applies it, and removes it from pendingRecapitalizationAssets,
leaving the residual for the next pass (HousePool.sol#L1562-L1598, HousePoolReconcilePlanLib.sol#L68-
L71). When senior and junior principal are both zero, applyClaimantRecapitalizationIntent assigns the
settled amount to Senior and sets the mark to the outstanding pending recapitalization passed as target
(HousePoolPendingPreviewLib.sol#L111-L122).

However, this is not idempotent when a raw cash shortfall leaves the recapitalization only partly settleable.
A second reconcile with no economic change re-subtracts the residual from the same physical equity,
writes the already-assigned Senior principal down to zero, re-enters the empty-waterfall branch, and
replaces the mark with the residual alone. A holder of wiped, transferable Junior shares triggers both
passes through the permissionless settleLpEpoch (HousePool.sol#L797-L821) with zero-value Junior
redemptions that are refunded, so the shares are kept.

When ordinary trading revenue arrives later, no Senior gap remains, so the waterfall credits it to Junior and
the share holder redeems it in USDG. Senior LPs permanently lose their recovery priority and the revenue
that would have restored them. The effect is limited to a recapitalization between the deficit D and 2D; above
2D Senior principal stays nonzero and the mark is preserved. The state also requires a prior wipe of both
tranches, a trader-claim cash shortfall, and governance calls to clearDegradedMode and recapitalizePool.
The result is theft of unclaimed yield.
