# Order execution shifts the already-capped basket price, diverging from the shift- then-cap liquidation path

- id: `execution-shifts-capped-basket-price`
- finding: IMM-SC-LOW-97893 (primary report #97893, @jacku705)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97893-sc-low-order-execution-applies-the-adverse-confidence-shift-to-the-already-cap-clamped-price-execution-liquidation-parity-break
- forge test in the submission: yes

## Description

PletherOracle caps prices at CAP_PRICE ($2.00) and moves execution and liquidation prices against the
trader by a confidence-based shift, with the liquidation path shifting the raw basket first and capping
second (`PletherOracle.sol#L341-L342`). The order-execution path, however, clamps the basket to the cap
in _snapshotFromBasket and only then applies the shift (`PletherOracle.sol#L557-L558`). When the raw
basket trades above the cap, downward-shifted fills (SHORT closes and LONG opens) land below the price
liquidation produces for the same exit, by the basket's excess over the cap up to the shift size: 20,000
units on a ~200,000,000 price, about 1 bp, at the stated policy. Under an extreme but governance-valid
confidence policy, these executions revert with PletherOracle__ZeroExecutionPrice while liquidation of the
same basket still succeeds. Nothing is stolen and no insolvency results: the contract fails to deliver its
promised execution price, but doesn't lose value.
