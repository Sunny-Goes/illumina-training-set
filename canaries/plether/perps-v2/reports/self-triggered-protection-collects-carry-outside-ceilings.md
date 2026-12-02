# Self-triggering a take-profit or stop-loss collects accrued carry outside the retained close ceilings and receipt

- id: `self-triggered-protection-collects-carry-outside-ceilings`
- finding: IMM-SC-LOW-97971 (primary report #97971, @tinnohofficial)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97971-sc-low-self-triggered-position-protection-collects-accrued-carry-outside-the-trader-s-retained-close-limits-and-the-close-s-authenticated-receipt
- forge test in the submission: yes

## Description

Position protection copies the trader's ceilings into each generated close and assesses protection carry
against them at execution, while the trigger bounty goes to msg.sender through engine.creditBounty, which
checkpoints the beneficiary's carry before crediting it (CfdEngine.sol#L483-L488).

However, the trigger path calls creditBounty unconditionally (OrderLiquidationBatchLogic.sol#L611-L620)
and lacks the self-payment branch used elsewhere, so a self-trigger sweeps all accrued carry to the pool
after the child close is queued with zero commitment carry.

The close then passes ceilings it fails on a third-party trigger: over 28 days, 301.75 USDG of carry is
collected against a 10 USDG ceiling, and the receipt reports a gross debit of 124 atoms. The ceilings and
receipt fail to deliver the promised bound, but no value is lost, since the carry is owed and reaches LPs in
full.
