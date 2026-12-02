# Withdrawal-guard interface NatSpec omits rejection conditions and misstates the margin threshold

- id: `insight-98538`
- finding: IMM-SC-INSIGHT-98538 (primary report #98538, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98538-sc-insight-withdrawal-guard-interfaces-omit-four-blockers-and-misstate-flat-account-and-margin-behavior
- forge test in the submission: no

## Description

While IWithdrawGuard says accounts without a position pass, CfdEngineSettlementSidecar.sol#L255-L305
rejects flat accounts on an active order settlement floor and open positions with unsettled carry or an
underfunded negative-VPI reserve, which neither interface documents, and ICfdEngineSettlementSidecar
also omits degraded mode and states initial-margin health. Tooling that treats either interface as the
function contract will build incomplete withdrawal preflights and misclassify valid reverts, with no funds at
risk.
