# IHousePool NatSpec omits the frozen, degraded and deficit blockers on new tranche deposit requests

- id: `insight-98820`
- finding: IMM-SC-INSIGHT-98820 (primary report #98820, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98820-sc-insight-document-that-frozen-degraded-and-terminal-deficit-states-reject-lp-entry-requests
- forge test in the submission: no

## Description

While `_entryStatusBlocked` closes admission of new tranche deposit requests when the oracle is frozen,
degraded mode is active or the terminal-NAV deficit is nonzero, the IHousePool NatSpec for
canAcceptTrancheDeposits omits these blockers and frozenLpFeeBps says only that entry activation is
deferred while frozen. SDKs, frontends or runbooks built from the interface may expect such a request to
queue, then retry it or misclassify the revert; no value is at risk and the correction is comment-only.
