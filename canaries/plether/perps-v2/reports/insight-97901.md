# Guardian settlement-hold NatSpec says LP request admission is unaffected, but the hold closes Senior deposits and unlocks committed ones

- id: `insight-97901`
- finding: IMM-SC-INSIGHT-97901 (primary report #97901, @W3B_SR_0xki)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97901-sc-insight-guardian-settlement-hold-natspec-says-lp-request-admission-is-unaffected-but-the-hold-closes-senior-admission-and-unlocks-committed-senior-deposits
- forge test in the submission: yes

## Description

The NatSpec on EmergencyPauseCoordinator.triggerLpEpochSettlementHold, IHousePoolEmergencyAdmin and
IPerpsLPViews states that the LP epoch settlement hold leaves request admission untouched, but under the
hold `_canAcceptTrancheDeposits` refuses Senior deposits, so requestDeposit reverts, and
cancelPendingDeposit releases committed Senior deposits from escrow. A guardian or front end relying on
that text will not anticipate that the hold closes Senior capacity and lets committed Senior capital exit
during the incident, although cancellation returns only the LP's own deposit.
