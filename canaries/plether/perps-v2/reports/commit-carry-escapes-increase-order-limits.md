# Carry realized at an increase order's commit escapes its pinned gross-debit and action-charge limits

- id: `commit-carry-escapes-increase-order-limits`
- finding: IMM-SC-LOW-97833 (primary report #97833, @c0mpos3r)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97833-sc-low-increase-commits-collect-carry-outside-pinned-limits-contract-fails-to-deliver-promised-returns-but-doesn-t-lose-value
- forge test in the submission: yes

## Description

Every order pins inclusive limits, maxGrossAccountDebitAssets and maxActionChargeAssets, and an increase's
commit realizes the position's accrued carry when lockReservedSettlement and
reserveCommittedOrderMargin lock its bounty and margin. However, the open branch of
_reserveExecutionBounty records only the bounty and leaves carryCollectedAssets at zero
(`OrderReservationAccounting.sol#L120-L128`), and execution adds the commitment to the assessment for
closes only (`CfdOrderPolicyEvaluator.sol#L65-L67`), so carry realized at an increase's commit is counted
at neither point. An increase pinned to its own assessed cost executes while also debiting all carry accrued
since the last checkpoint: 31.134060 USDG beyond the gross-debit limit after 28 days on a 1,000-lot
position, where the same-size close reverts with CommitmentBoundExceeded. The carry is owed regardless, so
the contract fails to deliver its promised per-order spending bound, but doesn't lose value.
