# Whole-UTC-day calendar overrides cannot cover partial-day Pyth closures, stalling exits and LP redemptions

- id: `whole-day-calendar-override-misses-partial-day-closures`
- finding: IMM-SC-MED-97601 (primary report #97601, @xylz)
- severity: medium
- impact: Temporary freezing of funds for at least 1 hour
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97601-sc-medium-cfdengine-s-whole-utc-day-calendar-cannot-follow-pyth-s-december-24-and-31-fx-early-close-freezing-open-positions-funds-and-matured-lp-redemptions-for-about-7-hours
- forge test in the submission: yes

## Description

The oracle-frozen regime is where the engine relaxes mark-freshness policy (`isOracleFrozen`), and
`marketStatus` enters it on its own only for the weekend window, from Friday 17:00 to Sunday 17:00 New
York time. Any other closure depends on governance overrides, and `applyCalendarConfig` stores each
override as a Unix day number, so an overridden day is frozen for its entire UTC day.

However, no setting covers a Pyth closure that spans only part of a UTC day, such as those on December 24
and 31. Without an override, the engine stays in the live regime while no oracle prints exist: close orders stay
pending at the `MevBoundary` check, which needs a publish time after commitment, and with open positions
`settleLpEpoch` requires a mark from the current epoch. With an override, the whole UTC day is frozen, so
closes use the cached mark and the fixed frozen-close spread even during the hours in which Pyth still
publishes. In the demonstrated case, exits and LP redemptions stalled for about seven hours, a temporary
freezing of funds for at least 1 hour.
