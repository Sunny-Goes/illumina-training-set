# Open orders whose execution window crosses the weekly FAD start can be filled pre-FAD and liquidated at FAD open

- id: `insight-98536`
- finding: IMM-SC-INSIGHT-98536 (primary report #98536, @blackgrease)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98536-sc-insight-opens-whose-execution-window-crosses-the-fad-start-can-be-liquidated-as-soon-as-fad-begins-with-no-price-move
- forge test in the submission: no

## Description

Commit validation bounds `executionWindowSeconds` only by `maxExecutionWindowSeconds` but never
compares the deadline with the next FAD start, so an open filled in the last second before FAD passes the
normal maintenance rate and fails the 3% FAD rate one second later at an unchanged price. The trader,
unable to addMargin before a position exists, will lose opening costs, keeper bounty and liquidation charge
($14.20 on a $10,000 position).
