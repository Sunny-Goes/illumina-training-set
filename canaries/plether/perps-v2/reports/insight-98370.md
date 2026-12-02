# Settlement-hold and keeper refund NatSpec contradict Senior deposit gating and the router-side refund ledger

- id: `insight-98370`
- finding: IMM-SC-INSIGHT-98370 (primary report #98370, @janneh2000)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98370-sc-insight-docs-and-natspec-disagree-with-the-code-on-settlement-hold-request-gating-the-router-eth-refund-ledger-and-senior-deposit-cancellation
- forge test in the submission: yes

## Description

While the triggerLpEpochSettlementHold NatSpec keeps LP request admission open, HousePool.sol#L480-
L485 refuses Senior deposits during the hold, and while the keeper entry-point NatSpec assigns ETH
refunds to the oracle, the router refunds the excess itself and credits failed refunds to
OrderRouterAdmin.claimableEth. Integrators and keepers following these comments will mis-handle Senior
deposit requests during a hold and look for failed refunds in the oracle's ledger, though the ETH stays
claimable through OrderRouterAdmin.claimBalance().
