# Six NatSpec comments give conflicting accounts of which LP requests the epoch settlement hold blocks

- id: `insight-98809`
- finding: IMM-SC-INSIGHT-98809 (primary report #98809, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98809-sc-insight-settlement-hold-natspec-gives-conflicting-request-admission-rules-across-tranche-and-request-type
- forge test in the submission: no

## Description

The settlement hold blocks only Senior deposit requests, through `_canAcceptTrancheDeposits` and
reserveSeniorDeposit, while Junior deposits and both tranches' requestRedeem stay open; however, four
comments (IHousePoolEmergencyAdmin, IPerpsLPViews, PerpsViewTypes, EmergencyPauseCoordinator) say
admission is unaffected and two (HousePool, IHousePool) say all Senior requests stop. Maintainers,
integrators and incident responders relying on these comments cannot derive one correct model of the
control, although no funds or runtime behavior are affected.
