# Liquidation plan and execution can disagree on cash versus claim because keeper carry is not modeled

- id: `insight-97871`
- finding: IMM-SC-INSIGHT-97871 (primary report #97871, @Web3Vinay)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97871-sc-insight-liquidation-plan-decides-claim-using-stale-keeper-carry-but-live-execution-realizes-the-keeper-s-carry-first-and-pays-cash-so-planliquidation-and-the-executed-liquidation-disagree
- forge test in the submission: no

## Description

planLiquidation sets freshPayoutIsImmediate from snapshot pool cash plus seized and collected
amounts, but execution first checkpoints the bounty-earning keeper, realizing that keeper's pending carry
into the pool, and then decides on live pool.totalAssets(), so a predicted deferred claim can become an
immediate cash payout. Trader value and pool NAV are unchanged, but the plan is not an exact preview:
whether a liquidation pays cash or records a claim depends on who the keeper is.
