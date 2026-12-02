# Queued unfillable close lets a dust partial close bypass the minOpenNotionalAssets floor

- id: `unfillable-close-lets-dust-partial-bypass-min-notional`
- finding: IMM-SC-LOW-99663 (primary report #99663, @manvi)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99663-sc-low-incomplete-low-44-fix-allows-a-dust-partial-close-to-bypass-the-configured-minimum-after-an-earlier-queued-close-fails
- forge test in the submission: yes

## Description

The Router applies the minOpenNotionalAssets floor (1,000 USDG at release) to partial closes and exempts a
close equal to the projected residual, so that only true full exits fall below it
(`OrderLiquidationBatchLogic.sol#L359-L364`). However, _queuedPosition subtracts earlier same-side
pending closes from the live position before their outcome is known
(`OrderLiquidationBatchLogic.sol#L384-L391`), and the Engine close planner never re-applies the floor. A
trader holding 100 lots queues a 99-lot close with an unreachable targetPrice, then a 1-lot close admitted
as a full residual close; the first fails on slippage and leaves the position intact, and the second executes as
a 100 USDG partial close, a tenth of the minimum. Only the trader's own position changes and no effect
beyond one size quantum was shown, but the dust close clears the shared FIFO queue: the contract fails to
deliver its promised minimum, but doesn't lose value.
