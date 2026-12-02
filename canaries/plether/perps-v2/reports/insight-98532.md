# reserveCloseOrderExecutionBounty NatSpec omits that partial closes revert on uncovered carry

- id: `insight-98532`
- finding: IMM-SC-INSIGHT-98532 (primary report #98532, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98532-sc-insight-clarify-that-uncovered-carry-blocks-partial-close-commitment-instead-of-remaining-unsettled
- forge test in the submission: no

## Description

The NatSpec of reserveCloseOrderExecutionBounty in CfdEngine and ICfdEngine says carry not covered by
margin or free settlement remains unsettled, but CloseCommitmentLib.project reverts with
`CfdEngine__PartialCloseCarryUnfunded` when a partial close leaves any carry uncovered, so only a full
close can commit with carry outstanding. A maintainer or integrator relying on that documentation may
expect a carry-indebted partial close to commit and mishandle the typed rejection.
