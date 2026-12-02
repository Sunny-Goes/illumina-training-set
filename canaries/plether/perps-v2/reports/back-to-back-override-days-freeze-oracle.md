# Back-to-back override days freeze the oracle past fadMaxStaleness, blocking closes, liquidations and LP settlement

- id: `back-to-back-override-days-freeze-oracle`
- finding: IMM-SC-HIGH-98416 (primary report #98416, @Magnum)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98416-sc-high-calendar-override-days-adjacent-to-the-weekend-exceed-fadmaxstaleness-frozen-closes-liquidations-lp-epoch-settlement-and-withdrawals-revert-for-3-24-h-temporary-freezing-of-funds
- forge test in the submission: yes

## Description

While the oracle is frozen, the protocol replays the engine's stored mark instead of reading Pyth and
accepts it only up to fadMaxStaleness, three days by default (CfdEngine.sol#L140). Operators install a final
live mark before each scheduled freeze, since a stale frozen mark cannot be repaired from a new live
payload during it (ORACLE_SYNCHRONIZATION.md#L78-L79).

MarketCalendarLib.marketStatus freezes the oracle from the Friday 17:00 New York close until the Sunday
reopen, and an override day freezes its whole UTC day (MarketCalendarLib.sol#L38-L53). Order execution,
liquidation and pool reconciliation take fadMaxStaleness as their age limit while frozen
(OracleFreshnessPolicyLib.sol#L49-L83), and the frozen path ignores supplied Pyth data, reverting with
PletherOracle__StalePrice once the stored mark is older (PletherOracle.sol#L729-L755). LP epoch
settlement (HousePool.sol#L824-L833) and withdrawals from accounts with open positions
(CfdEngineSettlementSidecar.sol#L278-L281) apply the same limit.

However, the calendar is never checked against the staleness budget. applyCalendarConfig stores any set
of override days (CfdEngine.sol#L689-L706) and proposeFreshnessConfig only rejects zero
(CfdEngineAdmin.sol#L207-L216), so overrides covering every day from Friday to Monday leave no live hour
for a keeper refresh.

With Sunday and Monday overridden, the freeze runs from Friday evening to Tuesday 00:00 UTC, and the
Friday mark goes stale about three hours before it ends. With Friday, Sunday and Monday overridden, as for
a Good Friday and Easter Monday closure, the freeze starts at Friday 00:00 UTC, and closes, liquidations, LP
epoch settlement and those withdrawals revert for just over 24 hours. Both configurations sit behind the 72-
hour TIMELOCK_DELAY (CfdEngineAdmin.sol#L20), longer than the outage. A Monday-only override leaves
Sunday evening live for a refresh, which prevents the outage. The result is temporary freezing of funds for at
least 24 hours.
