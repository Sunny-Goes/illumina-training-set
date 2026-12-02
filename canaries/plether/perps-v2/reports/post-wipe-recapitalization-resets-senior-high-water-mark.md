# Post-wipe recapitalization resets the Senior high-water mark and diverts later recovery to wiped Junior shares

- id: `post-wipe-recapitalization-resets-senior-high-water-mark`
- finding: IMM-SC-LOW-97715 (primary report #97715, @Furk_jr)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97715-sc-low-recap-after-a-full-tranche-wipe-resets-the-senior-high-water-mark-diverting-senior-restoration-value-to-wiped-junior
- forge test in the submission: yes

## Description

The LP waterfall records a Senior high-water mark so that recovery restores Senior before Junior takes
surplus, and applyClaimantRecapitalizationIntent routes owner recapitalization of an empty pool through
a dedicated bootstrap branch (`HousePoolPendingPreviewLib.sol#L118-L122`). However, absorbLoss zeroes
both principals while preserving the mark, so after a full two-tranche wipe and the documented
recapitalizePool and clearDegradedMode runbook, that branch overwrites the pre-loss mark with the
recapitalization amount instead of keeping the higher value. Senior is then restored only up to that amount,
and later recovery or revenue above it is credited to the already-wiped Junior shares: about 601,036 USDG
in the demonstrated scenario. Part of the recapitalization also stays in unassignedAssets, which blocks new
LP deposits until the owner assigns it. Total pool value is unchanged, so the contract fails to deliver the
promised Senior restoration, but doesn't lose value.
