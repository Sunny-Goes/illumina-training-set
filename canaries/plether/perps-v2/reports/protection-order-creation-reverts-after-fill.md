# Take-profit and stop-loss creation reverts after any order fill because the accepted basket lags the Engine mark

- id: `protection-order-creation-reverts-after-fill`
- finding: IMM-SC-LOW-97622 (primary report #97622, @jack0x0000001)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97622-sc-low-positionprotectionbook-stale-accepted-basket-check-after-order-fills-makes-stop-loss-creation-revert
- forge test in the submission: yes

## Description

createPositionProtection, replacePositionProtection and commitOpenOrderWithProtection share
_freshProtectionObservation, whose _acceptedMarkInstalled guard explicitly accepts an accepted basket
older than the Engine mark (PositionProtectionBook.sol#L880-L894), the normal state after a delayed-order
fill advances the mark without writing _acceptedBasket.

However, the helper first calls oracle.getLatestPrice(MarkRefresh), which reverts with
PletherOracle__PriceOutOfOrder whenever the basket's publish time is older than the mark
(PletherOracle.sol#L892-L896), so the accepted mark-ahead branch is never reached.

After any account's fill on the non-frozen market, traders cannot place, replace or attach take-profit and
stop-loss protection until a fresh updateMarkPrice realigns the basket, and the next fill breaks it again. The
protection feature fails to deliver what it promises, but no funds move and no value is lost.
