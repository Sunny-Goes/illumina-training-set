# Permissionless retryPositionProtectionClose consumes the Latched state before the owner can amend unexecutable close limits

- id: `permissionless-protection-retry-consumes-latched-state`
- finding: IMM-SC-HIGH-97592 (primary report #97592, @go4ko)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97592-sc-high-permissionless-atomic-protection-retries-prevent-owners-from-repairing-close-limits-and-freeze-position-margin-for-over-24-hours
- forge test in the submission: yes

## Description

PositionProtectionBook keeps one full-position take-profit/stop-loss protection per account and queues a
close when it triggers. If that close attempt fails or expires while the position is unchanged,
handleFailedProtectionAttempt moves the protection to Latched (PositionProtectionBook.sol#L662-L668).
The interface defines that state as the owner's window: amendLatchedPositionProtectionCloseLimits "lets
the owner change close limits after a failed attempt relatches, before a fresh retry"
(IPositionProtectionActions.sol#L32-L37).

The amendment accepts only the owner, only in Latched, and only with no pending order
(PositionProtectionBook.sol#L315-L328). retryPositionProtectionClose checks the same status but not
the caller, and queues a new child close (PositionProtectionBook.sol#L382-L406) that reuses the stored
limits and the 60-second default execution window (OrderLiquidationBatchLogic.sol#L657-L680,
OrderExecutionOrchestrator.sol#L10-L14). expireOrder is open to anyone once the deadline passes
(OrderRecoverySidecar.sol#L49-L64). While the protection is active, the owner can neither cancel it
(PositionProtectionBook.sol#L412-L419) nor commit an ordinary close, which reverts with
OrderRouter__ProtectionActive (OrderLiquidationBatchLogic.sol#L313-L315).

However, nothing reserves the Latched state for the owner. A contract that calls expireOrder and
retryPositionProtectionClose in one transaction returns the protection to Triggered with a fresh live child
before any owner transaction runs, and the owner's amendment then reverts with
OrderRouter__ProtectionNotLatched.

When the stored limits cannot execute, repeating that call at each 60-second deadline keeps an
unexecutable close queued, the full position open and its margin encumbered; 1,441 cycles exceed 24
hours. An owner whose own atomic expire, amend and retry batch is included before the attacker's call
recovers the protection, and the position stays exposed to liquidation throughout. The result is temporary
freezing of funds for at least 24 hours.
