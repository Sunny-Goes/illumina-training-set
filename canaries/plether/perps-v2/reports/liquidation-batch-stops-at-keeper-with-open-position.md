# executeLiquidationBatch stops at index 0 for keepers that hold an open position

- id: `liquidation-batch-stops-at-keeper-with-open-position`
- finding: IMM-SC-LOW-97836 (primary report #97836, @Nyko)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97836-sc-low-executeliquidationbatch-stops-at-index-0-on-every-call-when-the-calling-keeper-holds-a-position-because-the-per-item-gas-budget-omits-the-keeper-s-curve-sync-and-carry-realization
- forge test in the submission: yes

## Description

executeLiquidationBatch returns the first unattempted index so a keeper can resume, and dispatches each
account under a fixed budget of minEngineGas plus 250k plus 600k per pending order, 850k at the default
minEngineGas for an account with no pending orders (OrderLiquidationBatchLogic.sol#L761-L766).

However, when the caller holds a position, _applyLiquidation also runs the keeper's terminal-curve sync
and _checkpointBountyRecipient carry realization in the same frame (CfdEngine.sol#L1331-L1338), about
286k gas the budget never counts. The first item runs out of gas, its empty revert stops the batch at index
0, and the rolled-back carry checkpoint makes every retry stop there again.

Such a keeper liquidates nothing and earns no bounty through the batch while paying the Pyth fee and ~1.1–
1.3M gas per attempt; the single-account path and flat callers still work. The batch fails to deliver its
promised returns, but no value is lost.
