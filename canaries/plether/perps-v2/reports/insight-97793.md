# _invertPythPrice truncates inverted basket components, systematically understating the basket price

- id: `insight-97793`
- finding: IMM-SC-INSIGHT-97793 (primary report #97793, @W3B_SR_0xki)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97793-sc-insight-pletheroracle-invertpythprice-rounds-half-up-at-1e-26-and-then-floors-to-1e-8-so-inverted-basket-components-are-always-truncated
- forge test in the submission: no

## Description

_invertPythPrice adds a half-up term at 26-decimal precision but then divides by 1e18, which floors the
result and discards that rounding, so every inverted component and its upperNorm confidence endpoint is
truncated toward zero. The basket price used for fills, marks and liquidation checks is therefore
systematically understated, by at most one 1e-8 unit per inverted component, which is negligible against the
0.1% maintenance margin.
