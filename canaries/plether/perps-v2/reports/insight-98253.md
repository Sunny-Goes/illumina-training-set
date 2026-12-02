# Expired full close is still projected as clearing the position, so an opposing open is admitted and forfeits its bounty

- id: `insight-98253`
- finding: IMM-SC-INSIGHT-98253 (primary report #98253, @blackgrease)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98253-sc-insight-flawed-validation-on-order-admissions-for-opposing-sides-when-failure-is-predictable
- forge test in the submission: no

## Description

The router rejects predictably invalid opens at commit, but `_queuedPosition` subtracts every pending
same-side close without checking its executionDeadline, so an expired full close still projects the position
as cleared and _validatedOpenBounty admits an opposing open. Once a keeper expires the close, the open
will revert with MUST_CLOSE_OPPOSING and the trader forfeits its reserved execution bounty to the keeper, a
loss confined to that trader.
