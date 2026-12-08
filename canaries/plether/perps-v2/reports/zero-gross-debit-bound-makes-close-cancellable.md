# Zero gross-debit bound makes a binding close cancellable after its fill price becomes public

- id: `zero-gross-debit-bound-makes-close-cancellable`
- finding: IMM-SC-LOW-99392 (primary report #99392, @godwinudo)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99392-sc-low-trader-controlled-execution-bounds-let-a-trader-cancel-a-binding-order-after-its-fill-price-is-known-turning-queued-closes-into-a-zero-cost-free-option-paid-for-by-lps
- forge test in the submission: yes

## Description

Committed orders are documented as binding and uncancellable, and recordCommitment checks the trader-
supplied maxGrossAccountDebitAssets only against carry collected at commit plus the close bounty, which is
zero (`OrderLifecycleBook.sol#L335-L341`). Execution, however, adds carry accrued since then, and the
resulting ConstraintViolation is terminal (`OrderRouterExecutionSidecar.sol#L879-L892`). A trader who
checkpoints carry with withdraw(account, 0) and commits a zero-bound close in the same second gets an
order that any keeper execution a second later deletes at no cost. Once the binding price is public, a
favourable move lets the order die and be re-committed at the better price, 348.92 USDG of LP loss on a
700,000-unit position with a 5 bps move; an adverse move lets the trader self-fill the stale tick by
checkpointing in the same second, a branch argued from code and not demonstrated end to end. The
contract fails to deliver its promised binding-order guarantee.
