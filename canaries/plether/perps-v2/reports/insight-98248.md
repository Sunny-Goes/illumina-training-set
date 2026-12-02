# Whitepaper promises a pre-maturity cancellation that healthy Senior TrancheVault deposits never allow

- id: `insight-98248`
- finding: IMM-SC-INSIGHT-98248 (primary report #98248, @Tradi3)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/98248-sc-insight-whitepaper-promises-pre-maturity-cancellation-of-firm-senior-deposits
- forge test in the submission: no

## Description

While the whitepaper states without qualification that a complete pending deposit is cancellable before
maturity, the `cancelPendingDeposit` guard treats every healthy Senior request as committed regardless of
epoch and reverts with TrancheVault__SeniorDepositCommitted, while an equivalent Junior request is
refunded. An LP may therefore commit Senior USDG expecting a pre-maturity exit that does not exist;
Senior deposits behave as designed and no funds are lost, so the harm is limited to the inaccurate
documentation.
