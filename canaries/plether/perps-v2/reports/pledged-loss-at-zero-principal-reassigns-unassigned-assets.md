# Collecting a losing trader's pledged loss at zero tranche principal reassigns quarantined unassignedAssets to surviving LP shares

- id: `pledged-loss-at-zero-principal-reassigns-unassigned-assets`
- finding: IMM-SC-MED-98994 (primary report #98994, @thimthor)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/98994-sc-medium-collecting-a-marked-trader-loss-transfers-quarantined-assets-to-existing-lp-shares
- forge test in the submission: yes

## Description

Quarantined value in unassignedAssets leaves only through the owner-only assignUnassignedAssets(),
which mints matching tranche shares, and terminal NAV already counts a losing trader's pledge-capped
price loss as a receivable through TerminalNavBookV2._curveInputFromEngine. On liquidation, the settlement
sidecar records the gross seizedAssets + actionChargeCollectedAssets as Revenue with CashArrived
(`CfdEngineSettlementSidecar.sol#L836-L843`), and carry collection records its cash the same way. When
both tranche principals are zero, HousePool.recordClaimantInflow() queues the whole amount as pending
revenue (`HousePool.sol#L646-L647`).

However, only the fee portion is new value; the rest merely replaces a receivable already in NAV.
planReconcile subtracts the gross pending bucket from snapshot.distributable before capping
unassignedAssets (`HousePoolReconcilePlanLib.sol#L68-L74`), so the receivable-replacing portion leaves
quarantine while the pending-revenue pass assigns it, with the genuine fee, to surviving shares.

In the reported scenario, liquidation cash of 14,284.456331 USDG contains only 609.521244 USDG of
genuine NAV growth, unassignedAssets drops by 13,924.642495 USDG, and a public LP redeems
14,531.710825 USDG. The scenario requires a prior owner recapitalization that left unassignedAssets
nonzero, both principals at zero with surviving shares, and a public liquidation of a losing trader. No LP's
principal is stolen, but the reassigned value can no longer be allocated through governance, damaging the
protocol.
