# HousePool.cancelPoolConfigProposal clears a pending pool-config proposal without emitting any event

- id: `insight-99154`
- finding: IMM-SC-INSIGHT-99154 (primary report #99154, @crypt0n1337)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/99154-sc-insight-housepool-cancelpoolconfigproposal-does-not-emit-an-event-breaking-the-consistent-governance-event-pattern-used-by-all-other-admin-cancel-functions
- forge test in the submission: no

## Description

Pool-config changes pass through a 72-hour owner timelock that emits PoolConfigProposed and
PoolConfigFinalized, but `cancelPoolConfigProposal` only deletes pendingPoolConfig and zeroes
poolConfigActivationTime, with no event declared or emitted, unlike every other config cancellation in the
perps contracts. Event-based monitors will keep treating a withdrawn proposal as pending, so LPs must poll
pendingPoolConfig and poolConfigActivationTime to learn the true state, with no funds at risk.
