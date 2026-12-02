# Permissionless liquidations have no sequencer-uptime check or post-restart grace period

- id: `insight-99417`
- finding: IMM-SC-INSIGHT-99417 (primary report #99417, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99417-sc-insight-liquidations-have-no-sequencer-downtime-grace-period-although-the-repository-s-spot-package-already-implements-one-with-a-sequencer-uptime-feed
- forge test in the submission: no

## Description

`_updateLiquidationSnapshot` gates liquidation pricing only by Pyth freshness (liquidationStalenessLimit,
15 seconds by default), while nothing in the perps contracts checks sequencer uptime, so any caller can
liquidate through the permissionless executeLiquidation or executeLiquidationBatch the moment the
Arbitrum sequencer resumes. Traders whose positions crossed maintenance margin during an outage will
be liquidated before they can add margin or close, though a grace window would shift bad-debt risk to LPs.
