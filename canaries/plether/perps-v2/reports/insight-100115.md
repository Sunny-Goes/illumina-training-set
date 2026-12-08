# CfdEngine, MarginClearinghouse and OrderRouter do not inherit the host interfaces their callers use

- id: `insight-100115`
- finding: IMM-SC-INSIGHT-100115 (primary report #100115, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/100115-sc-insight-enforce-engine-clearinghouse-and-router-host-abi-conformance-at-compile-time
- forge test in the submission: no

## Description

Sidecars, books and delegated logic call CfdEngine, MarginClearinghouse and OrderRouter through typed
host interfaces such as ICfdEngineSettlementHost, IMarginClearinghouse and IOrderRouterExecutionHost,
but the inheritance lists never declare them, so the compiler does not keep signatures aligned. The ABIs
match today, but a one-sided edit would compile and surface only at runtime as a revert or misdecoded
return on settlement, liquidation, execution or protection paths, possibly requiring redeployment of
immutably bound sidecars.
