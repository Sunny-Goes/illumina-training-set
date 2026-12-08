# Reversible mark-to-market loss truncates governance-quarantined unassignedAssets and routes their recovery to LP principal

- id: `mark-loss-truncates-quarantined-unassigned-assets`
- finding: IMM-SC-MED-97848 (primary report #97848, @TaiChi_Audit_Group)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97848-sc-medium-temporary-deficits-transfer-unassigned-assets-to-lps
- forge test in the submission: yes

## Description

unassignedAssets holds pool value with no LP claimant path, such as recapitalization beyond Senior's
restoration need, and requires explicit assignment rather than silently becoming windfall LP ownership
(`INTERNAL_ARCHITECTURE_MAP.md#L75`). On every fresh-mark reconciliation, planReconcile caps it to the
remaining distributable value, and when claimed principal is zero it seeds everything above that capped
balance into the waterfall (`HousePoolReconcilePlanLib.sol#L73-L81`); HousePool._reconcile persists the
result.

The cap, however, discards the difference instead of recording it as a recovery target, even when the drop
comes only from an open position's reversible terminal price delta and no settlement token has left the pool.
When the mark reverses, applyRevenueIntent restores Senior and then credits Junior with the recovered
equity (`HousePoolPendingPreviewLib.sol#L168-L187`) rather than rebuilding the reserve.

A permissionless LP-epoch settlement at an adverse tick forces the truncation and wipes tranche principal.
Junior shares that are worthless at that point can pass to a fresh holder, who redeems the windfall after the
trader closes at entry; the owner only performs an honest recapitalization. With release parameters and a
1% basket move, 51.973486 USDG of recovered equity goes to Junior instead of back to unassignedAssets.
The diverted value is lost to governance assignment and leaves the pool once redeemed, with no recovery
path, damaging the protocol.
