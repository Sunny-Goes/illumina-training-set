# Binding order can be cancelled after its fill print by withdrawing the free settlement it depends on

- id: `binding-order-cancelled-by-withdrawing-free-settlement`
- finding: IMM-SC-LOW-97733 (primary report #97733, @xylz)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97733-sc-low-committed-minority-side-increases-can-be-cancelled-after-the-fill-print-for-0-20-usdg-cfdengine-funds-vpi-reserve-from-free-settlement-withdrawable-from-marginclearinghouse
- forge test in the submission: yes

## Description

Committed orders are binding and fill at the first price printed after commit, yet execution funds a new VPI
rebate reserve first from the account's resultingFreeSettlementAssets and returns
LIQUIDATION_RESERVE_UNFUNDED when the remaining pledge cannot cover the liquidation-reserve increase
(CfdEnginePlanLib.sol#L564-L577).

However, the commit reserves only margin and bounty, and the withdrawal guard for an account that
already holds a position checks carry, VPI reserve and health but not pending orders
(CfdEngineSettlementSidecar.sol#L283-L304).

A trader holding a minority-side position with negative lifetime VPI can watch the fill print and, when it is
adverse, withdraw that settlement or lock it with a second unfillable order, so the order fails terminally with
a full margin refund for the ~0.20 USDG opening bounty. In a 2,000,000-token, 30 bps adverse case,
HousePool forgoes about 6,199.89 USDG and the treasury 1,602.40 USDG. The binding outcome is not
delivered, but no deposited principal is lost.
