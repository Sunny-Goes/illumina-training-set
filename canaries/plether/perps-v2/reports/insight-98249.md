# SECURITY.md claims confidence-width validation for oracle-frozen closes that the frozen basket path does not perform

- id: `insight-98249`
- finding: IMM-SC-INSIGHT-98249 (primary report #98249, @Tradi3)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98249-sc-insight-security-md-says-frozen-closes-retain-confidence-validation-but-the-oracle-replays-a-cached-mark
- forge test in the submission: no

## Description

SECURITY.md says oracle-frozen voluntary closes retain aggregate confidence-width validation, but while
policy.oracleFrozen is set _resolveCurrentBasket returns `_frozenBasket`, which replays the last engine
mark with only a staleness check, ignores any supplied Pyth payload and synthesizes confidence as a fixed
ratio of the mark. A reviewer or keeper integrator trusting the guide will misjudge frozen-mode oracle
guarantees, for example by expecting fresh Pyth data to improve confidence during a freeze.
