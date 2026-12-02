# Close-order bounds are checked before commitment carry is included, so failure evidence misreports the constraint and actual

- id: `close-bounds-checked-before-commitment-carry`
- finding: IMM-SC-LOW-98200 (primary report #98200, @Lester)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98200-sc-low-assesscommittedorder-enforces-close-bounds-in-two-passes-commitment-carry-only-in-the-second-the-public-view-and-the-authenticated-receipt-report-a-non-canonical-constraint-and-an-underst
- forge test in the submission: yes

## Description

A committed close's bounds are meant to be checked in canonical ConstraintKind order on values that
count commitment carry once, yet assessCommittedOrder first runs _evaluateClose, which enforces them
without that carry, and only then calls _includeCommitment to add it and enforce them again
(CfdOrderPolicyEvaluator.sol#L64-L67).

Because _enforceBounds reverts on the first violation (CfdOrderPolicyEvaluatorBase.sol#L489-L516), a first-
pass failure reports an actual without the commitment carry, or names a later constraint such as
ExplicitFees while ActionCharge is the real first breach.

The authenticated receipt and public view carry that evidence, for example 4,000,128 against a true gross
debit of 6,784,079. Traders and integrators that re-quote from it raise the wrong limit or too little, and the
close fails again, costing gas and delay. The order outcome is unchanged: the evidence fails to deliver what
is promised, but no value is lost.
