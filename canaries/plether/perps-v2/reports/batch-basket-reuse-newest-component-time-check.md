# Batch basket reuse checks every Pyth feed against the newest component time, reverting batches on ordinary payloads

- id: `batch-basket-reuse-newest-component-time-check`
- finding: IMM-SC-MED-97603 (primary report #97603, @Griffinf)
- severity: medium
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97603-sc-medium-executeorderbatch-reverts-as-a-whole-whenever-pyth-component-publish-times-differ-because-batch-cache-reuse-checks-every-stored-feed-against-the-newest-component-time
- forge test in the submission: yes

## Description

When keepers execute several orders through executeOrderBatch, PletherOracle lets a later order reuse an
already proven historical basket, re-proving that Pyth storage covers each configured feed. On the fresh
historical path, each parsed feed is checked against its own publish time (`PletherOracle.sol#L624-L626`).

On the reuse branch, however, every feed is checked against cache.publishTime, the basket's newest
component time (`PletherOracle.sol#L262-L266`), because BatchOrderPriceCache stores only publishTime
and oldestPublishTime. Component feeds normally publish at different times, which the oracle's divergence
tolerance permits. With two orders committed at C and C+1 and a payload carrying feed 1 at C+4 and feed 2
at C+5, the first order passes, the second qualifies for reuse, and the check requires feed 1's stored C+4 to
reach C+5, reverting with StoredFeedBehind. The Router's catch absorbs only HistoricalParserFailure
(`OrderRouterExecutionSidecar.sol#L1019-L1027`), so the whole batch rolls back.

Keepers will lose gas and Pyth fees on each reverted batch, earlier items will be undone, and execution will
be delayed until keepers fall back to single-order calls, which fill the same orders with the identical payload.
The failure does not occur when a third party has already pushed newer Pyth storage for every feed.
Committing a small order right after a victim's order can hold that order in this failure, though this targeting
has not been demonstrated end to end. The contract fails to deliver promised returns, but doesn't lose
value.
