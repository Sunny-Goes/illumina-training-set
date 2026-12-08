# IPletherOracle NatSpec misstates snapshot publishTime as the earliest component time and forbids the supported empty-payload replay

- id: `insight-97794`
- finding: IMM-SC-INSIGHT-97794 (primary report #97794, @W3B_SR_0xki)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97794-sc-insight-ipletheroracle-natspec-contradicts-the-implementation-snapshot-publishtime-is-the-newest-component-time-since-the-med-23-fix-and-empty-payloads-are-valid-replays
- forge test in the submission: no

## Description

IPletherOracle documents a snapshot's publishTime as the earliest component time and each
pythUpdateData parameter as nonempty, but PletherOracle stores the newest component time in
`publishTime` and treats an empty payload as a zero-fee replay of the accepted live basket. Integrators
reasoning from the documented value, which the router installs as the engine mark time, will overestimate
component freshness, and keepers following the docs will miss the supported replay path.
