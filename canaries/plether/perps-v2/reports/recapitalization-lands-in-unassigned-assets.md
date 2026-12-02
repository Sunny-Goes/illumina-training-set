# Owner recapitalization lands in the ownerless unassignedAssets bucket after Senior- gap-first reconciliation

- id: `recapitalization-lands-in-unassigned-assets`
- finding: IMM-SC-HIGH-97968 (primary report #97968, @tinnohofficial)
- severity: high
- impact: Permanent freezing of unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/97968-sc-high-incomplete-med-12-fix-after-partial-senior-impairment-later-lp-revenue-displaces-the-owner-s-recapitalization-into-unassignedassets
- forge test in the submission: yes

## Description

`recapitalizePool` funds "non-dilutive claimant recapitalization" from the engine owner's wallet: the cash
moves into HousePool, no shares are minted, and allocation "occurs through normal pool reconciliation".
Value with no share owner is held in `unassignedAssets`, "reserved until explicit assignment" through the
owner's `assignUnassignedAssets`, which assigns the whole balance to one tranche and mints matching
shares to a receiver.

When reconciliation settles a pending recapitalization, `applyClaimantRecapitalizationIntent` applies a
Senior-gap-first order: it restores Senior principal up to its high-water mark and sends any remainder to
unassignedAssets, and recapitalization never accrues to Junior principal.

However, in the demonstrated case the recapitalization reaches no share owner: after this reconciliation the
ownerless amount equals the owner's recapitalization cash, and Junior ends exactly where it would have
been had the owner never recapitalized.

The cash stays in the ownerless bucket awaiting assignment, and while it sits there
`trancheDepositsAllowed` blocks tranche deposits. The result is permanent freezing of unclaimed yield.
