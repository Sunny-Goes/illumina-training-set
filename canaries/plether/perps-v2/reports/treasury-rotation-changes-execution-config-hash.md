# A scheduled treasury rotation changes the execution config hash, letting a third party clear config-pinned orders for their bounties

- id: `treasury-rotation-changes-execution-config-hash`
- finding: IMM-SC-LOW-97602 (primary report #97602, @Griffinf)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97602-sc-low-a-scheduled-treasury-rotation-changes-the-execution-config-hash-with-no-transaction-so-every-pinned-pending-order-becomes-clearable-by-anyone-and-the-clearer-is-paid-each-victim-s-open-bo
- forge test in the submission: yes

## Description

A config-pinned order carries an expectedConfigHash that must equal `currentExecutionConfigHash`, a
digest that includes protocolTreasury(), and on a mismatch it ends with terminal ConfigMismatch
(`OrderRouterExecutionSidecar`). However, a treasury successor scheduled through
`proposeProtocolTreasury` takes effect by timestamp alone (`_activeTreasury`), at an activation time
announced on-chain in advance (`ProtocolTreasuryProposed`), and the config hash changes with it. A third
party can then clear the pinned orders and receive their reserved bounties (`_settleTerminalBounty`). Each
affected account has its margin refunded but pays one extra bounty, roughly 0.20 USDG, when it resubmits.
The contract fails to deliver promised returns, but doesn't lose value.
