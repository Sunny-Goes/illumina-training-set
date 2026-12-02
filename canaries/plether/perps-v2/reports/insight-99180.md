# MarginClearinghouse.deposit(address,uint256) lacks the nonReentrant guard its sibling entry points apply

- id: `insight-99180`
- finding: IMM-SC-INSIGHT-99180 (primary report #99180, @crypt0n1337)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/MarginClearinghouse.sol
- submission: https://reports.immunefi.com/plether/99180-sc-insight-deposit-is-the-only-user-facing-function-on-marginclearinghouse-without-nonreentrant-breaking-the-contract-s-otherwise-consistent-reentrancy-guard-pattern
- forge test in the submission: no

## Description

While depositMargin, depositFor, withdraw and withdrawMargin hold the clearinghouse reentrancy lock,
MarginClearinghouse.sol#L348-L353 does not, so its _deposit call pulls the settlement token and calls the
engine's carry realization without the lock. No reentrancy is reachable today because USDG has no transfer
callbacks, so this defense-in-depth gap would expose clearinghouse state only if a callback-capable
settlement token or wrapper were introduced.
