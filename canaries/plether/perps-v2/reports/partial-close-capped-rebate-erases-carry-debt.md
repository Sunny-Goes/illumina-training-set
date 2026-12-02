# Partial close with a cash-capped VPI rebate erases carry debt that accrued after commitment

- id: `partial-close-capped-rebate-erases-carry-debt`
- finding: IMM-SC-LOW-99933 (primary report #99933, @nemveer)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99933-sc-low-partial-close-erases-unpaid-carry-when-a-vpi-rebate-is-cash-capped
- forge test in the submission: yes

## Description

A partial close is rejected at commit when the account already owes unsettled carry, and at execution any
carry the trader cannot pay is netted into the price-impact rebate (`CfdEnginePlanLib.sol#L1041-L1044`),
whose paid amount is capped at free pool cash. However, when both the gross and the carry-reduced
rebate exceed that cap, the deduction retains no cash, and _applyClose sets unsettledCarryAssets to zero
right after _realizeCarryFromSettlement records the shortfall, even though part of the position stays open
(`CfdEngine.sol#L1313-L1318`). Carry that accrues between commit and execution, after pool cash is
drained (for example by the same party's Junior LP redemption), is therefore erased: 33,114 atoms, about
0.033 USDG, in the demonstrated case. The debt stays at zero even after recapitalization, and no attacker
profit or repeatable extraction was shown. The contract fails to deliver the carry returns owed to LPs.
