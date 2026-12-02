# Public liquidation docs describe written-off price loss as protocol bad debt that the engine never records

- id: `insight-97800`
- finding: IMM-SC-INSIGHT-97800 (primary report #97800, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97800-sc-insight-correct-the-liquidation-documentation-excess-price-loss-is-written-off-not-booked-as-protocol-bad-debt
- forge test in the submission: no

## Description

While the public liquidation and LP-waterfall docs describe uncovered liquidation loss as protocol bad debt
tracked by an accumulated bad-debt counter, the settlement sidecar only emits `PriceLossWrittenOff` for
loss beyond the account's claim-plus-pledge cap and records no debt balance, getter or clearing function.
Risk monitors, LP dashboards, integrators and incident procedures built on the documented model may look
for or act on a balance the protocol never records; no funds are lost, and a documentation correction
resolves it.
