# IProtocolViews.getProtocolStatus NatSpec omits the Paused phase the status view can return

- id: `insight-98816`
- finding: IMM-SC-INSIGHT-98816 (primary report #98816, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98816-sc-insight-document-paused-in-iprotocolviews-instead-of-describing-every-remaining-phase-as-active
- forge test in the submission: no

## Description

The getProtocolStatus() NatSpec at IProtocolViews.sol#L9-L15 lists only Configuring, Degraded and
Active otherwise, while the ProtocolPhase enum also defines Paused, which the status view returns as uint8
value 3 when the Router admin is paused. Consumers mapping phases from the interface will treat that
value as unknown or show a paused protocol as active in status pages and alerts, with no effect on funds or
runtime behavior.
