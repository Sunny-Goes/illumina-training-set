# cancelPendingDeposit offers no exit for matured LP deposits while entry activation is deferred

- id: `insight-97618`
- finding: IMM-SC-INSIGHT-97618 (primary report #97618, @L4rp)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/97618-sc-insight-matured-lp-deposit-requests-have-no-cancellation-path-while-activation-is-deferred-extend-the-senior-hold-escape-to-all-deferral-causes-and-both-tranches
- forge test in the submission: yes

## Description

cancelPendingDeposit refunds a committed deposit only on epoch rejection, projected terminal wipe,
projected Senior impairment or a Senior settlement hold, but its escape predicate ignores paused(),
oracleFrozen, degradedMode and deficit, the states in which HousePool defers entry activation. The
escrowed USDG stays locked for the whole deferral, a measured ~47 hours across the weekly FX freeze and
unbounded under pause or degraded mode, while share holders still redeem.
