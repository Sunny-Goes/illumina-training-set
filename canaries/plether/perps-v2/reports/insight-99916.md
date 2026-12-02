# PletherOracle accepts anomalous single-leg Pyth quotes without per-leg bounds, distorting the basket mark

- id: `insight-99916`
- finding: IMM-SC-INSIGHT-99916 (primary report #99916, @SuitableAstrix)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99916-sc-insight-missing-per-leg-price-bounds-in-pletheroracle-allows-extreme-pyth-quotes-price-1-to-silently-distort-the-basket-mark
- forge test in the submission: no

## Description

`_computeBasketPriceFromFeeds` checks each Pyth leg only for a positive price and, if inverted, confidence
below price, never against basePrices[i], so a signed price of 1 zeroes a normal leg or pushes an inverted
one past CAP_PRICE, where it is clamped rather than rejected. Given such an anomalous upstream Pyth
quote, orders and liquidations will execute at the distorted mark, liquidating leveraged positions at a false
price and letting the favored side close at windfall profits.
