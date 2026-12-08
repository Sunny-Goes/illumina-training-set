# CfdEngine keeps the default renounceOwnership(), so a renounced owner leaves degraded mode permanently latched

- id: `renounce-ownership-latches-degraded-mode`
- finding: IMM-SC-LOW-97610 (primary report #97610, @Web3Vinay)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97610-sc-low-low-59-fix-is-incomplete-cfdengine-and-cfdengineadmin-still-allow-renounceownership-which-makes-degraded-mode-permanent
- forge test in the submission: yes

## Description

CfdEngine latches degradedMode, which switches risk-increasing operations off, when
`_enterDegradedModeIfInsolvent` finds pool cash below maximum liability, and only the owner can unlatch
it through `clearDegradedMode()`, while HousePool overrides `renounceOwnership()` to revert because
governance must retain emergency recovery authority. However, CfdEngine inherits Ownable2Step through
`CfdTreasury` without the same override, so its default renounceOwnership() remains callable. Once the
engine owner renounces, clearDegradedMode() can no longer be called and any latched degradedMode stays
set, even after pool solvency recovers. Reaching this state requires the owner itself to renounce, by mistake
or through a compromised key. The contract fails to deliver promised returns, but doesn't lose value.
