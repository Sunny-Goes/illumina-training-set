# Execution fee withheld on a profit close stays unattributed in pool custody when free pool cash is short

- id: `withheld-execution-fee-unattributed-in-pool-custody`
- finding: IMM-SC-LOW-98727 (primary report #98727, @Matgothmog)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98727-sc-low-collected-execution-fee-is-reported-fully-recovered-but-its-treasury-delivery-is-cash-capped-the-residual-is-credited-to-no-party-and-survives-the-netting-fix-a-profit-close-at-low-pool-c
- forge test in the submission: no

## Description

On a profit close the execution fee is withheld from the trader's gain and the full uncredited fee is excluded
from retained LP revenue (CfdEngineSettlementSidecar.sol#L615-L616), on the expectation that
_settleProtocolFeeTopUp delivers it to the treasury from free pool cash.

However, the top-up is capped at pool.getSettlementFreeAssets() and returns without recording any
shortfall (CfdEngineSettlementSidecar.sol#L918-L923). When free cash sits at the withdrawal floor, which a
single LP redemption can cause, the undelivered fee is credited to neither the treasury, LP revenue nor
unassignedAssets, although the accounting spec requires value with no claimant to sit in that bucket.

The treasury is underpaid by up to the fee on each such close, 2,400 USDG on a 4.0M USDG notional close
at 4 bps, and the value stays in pool custody with no owner. The fee is not delivered, but no user or LP value
is lost.
