# Queued-position walk makes two unused MarginClearinghouse reads per pending order on every commit

- id: `insight-100082`
- finding: IMM-SC-INSIGHT-100082 (primary report #100082, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/100082-sc-insight-queued-position-projection-walk-pays-two-unused-clearinghouse-reservation-reads-per-pending-order
- forge test in the submission: no

## Description

On every open or close commit, _queuedPosition walks the account's pending orders through
getPendingOrderView and uses only isClose, side, sizeDelta and the next-order link, while that view makes
two external `MarginClearinghouse` calls whose values the walk discards. Traders will pay avoidable gas
growing with queue depth, about 22.1k per walked order and up to 687,170 gas per commit at the 32-order
ceiling, though part of that saving may come from fewer order-record reads.
