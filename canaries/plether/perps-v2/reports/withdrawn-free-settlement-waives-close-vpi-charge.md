# Withdrawing free settlement before a full close leaves its positive VPI charge uncollectible and waived

- id: `withdrawn-free-settlement-waives-close-vpi-charge`
- finding: IMM-SC-MED-99795 (primary report #99795, @Paludo0x)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/MarginClearinghouse.sol
- submission: https://reports.immunefi.com/plether/99795-sc-medium-a-pending-full-close-allows-margin-withdrawal-that-waives-vpi-charges-owed-to-the-pool
- forge test in the submission: yes

## Description

A full close may waive only the part of an action charge that the account cannot pay.
`_planCloseActionSettlement` sums positive VPI, execution fee, frozen spread and unpaid carry into one
action charge, and `_planCloseCashSources` collects it from new price gain, VPI backing, spendable action
reserve, free settlement, released margin and committed order margin, then waives the remainder.
Separately, `_withdraw` lets the owner debit free settlement whenever the engine's withdrawal guard and
the locked-bucket checks pass.

However, neither path accounts for a full close that is pending or about to be committed. A trader who
withdraws free settlement after committing a full close, or immediately before committing it, at the same
basket mark removes cash that would have paid the positive VPI charge. The close then waives part of a
charge the account was able to pay. In the demonstrated case the withdrawal improved the trader's
outcome by about 3,769 USDG and reduced HousePool assets by the same amount, and a selected Junior
redemption paid about 377 USDG less. The pool and its LPs lose revenue the close should have collected:
griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol).
