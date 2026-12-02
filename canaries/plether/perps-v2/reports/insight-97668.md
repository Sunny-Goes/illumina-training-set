# TrancheVault ERC-4626 share price flips between two NAVs on the 60-second mark-staleness clock

- id: `insight-97668`
- finding: IMM-SC-INSIGHT-97668 (primary report #97668, @janneh2000)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/97668-sc-insight-tranchevault-totalassets-converttoassets-flip-between-two-navs-on-the-60-s-mark-freshness-clock-dropping-collected-revenue-and-hiding-lp-losses
- forge test in the submission: yes

## Description

While totalAssets and convertToAssets price shares from HousePool.getPendingTrancheState, the reconcile
planner returns early once the mark is older than markStalenessLimit (60 seconds by default), so with
open positions the views drop collected revenue and mark-to-market changes. External readers will
therefore see a share price that flips with oracle freshness alone, understated after revenue collection and
overstated after LP losses, while settlement pricing, which always runs on a fresh mark, is unaffected.
