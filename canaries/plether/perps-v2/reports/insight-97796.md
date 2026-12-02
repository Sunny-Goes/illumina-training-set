# OrderRouter NatSpec assigns ETH refunds to the oracle while the router keeps an eventless deferred-refund ledger

- id: `insight-97796`
- finding: IMM-SC-INSIGHT-97796 (primary report #97796, @W3B_SR_0xki)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97796-sc-insight-orderrouter-natspec-says-the-oracle-refunds-excess-eth-but-the-router-refunds-it-into-a-ledger-that-emits-no-credit-event
- forge test in the submission: no

## Description

The OrderRouter NatSpec for updateMarkPrice and executeLiquidation says the oracle handles ETH
refunds, but the router forwards only the Pyth fee and refunds the excess itself in
OrderLiquidationBatchLogic.sol#L846-L858, crediting a failed transfer to OrderRouterAdmin.claimableEth
through creditClaimableEth, which, like claimBalance(), emits no event. A keeper whose refund fails will
search the oracle's ledger and events and find nothing, with no log pointing to the ETH, which remains
recoverable through claimBalance().
