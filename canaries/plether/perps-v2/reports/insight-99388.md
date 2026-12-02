# settleTraderClaim pays out before decrementing the claim ledger, relying on the reentrancy guard

- id: `insight-99388`
- finding: IMM-SC-INSIGHT-99388 (primary report #99388, @Bozwkd)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99388-sc-insight-cei-deviation-in-cfdengine-settletraderclaim-claim-ledger-is-decremented-after-the-external-payout
- forge test in the submission: yes

## Description

settleTraderClaim pays the claim before consuming it: _payTraderClaim runs pool.payOut and the
clearinghouse credit first, and both claim ledgers are decremented only afterwards, so during the payout
the claim still looks payable and the solvency gate still passes. Only the nonReentrant guard and USDG's
lack of transfer hooks block a second settlement today, so if either changes the same claim could be paid
twice from HousePool LP assets.
