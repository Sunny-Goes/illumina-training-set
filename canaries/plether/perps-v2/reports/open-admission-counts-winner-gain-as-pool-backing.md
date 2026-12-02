# Open admission counts an open winner's marked gain as pool backing, so one same-price close latches degraded mode

- id: `open-admission-counts-winner-gain-as-pool-backing`
- finding: IMM-SC-MED-97605 (primary report #97605, @Nescient)
- severity: medium
- impact: Smart contract unable to operate due to lack of token funds
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97605-sc-medium-open-admission-spends-cash-already-owed-to-open-winners-so-one-same-price-close-latches-degraded-mode-and-blocks-all-new-trading
- forge test in the submission: yes

## Description

Every risk-increasing open must leave post-operation E >= L + B, where E is pool cash net of recorded
trader claims and L is the larger directional maximum payout (`SECURITY.md#L339`).
_applyOpenSettlementBufferAfterPlan enforces this through buildSolvencyState and getMaxLiability
(`CfdEnginePlanLib.sol#L755-L772`), and L comes from entry-based endpoint payouts that do not move
with the mark.

Neither input, however, reflects an open winner's marked gain. The gain is not a recorded claim until the
position closes, so cash already owed to that winner still counts inside E as backing for the new position,
although the engine already measures it in terminalNavSnapshot().terminalLpPriceDeltaAssets.

In the reported scenario, a 1,000,000 USDG pool holds 400,000 LONG and 600,000 SHORT at 1.00. After a
5% move, a 560,000 LONG is admitted at 1.05 with E of 1,000,694.30 against L + B of 990,470. When the
SHORT closes at the same price, E falls to 975,309.17 while L stays at 988,000, a 12,690.83 USDG shortfall;
a 50% move produces a shortfall above 185,000 USDG. _enterDegradedModeIfInsolvent then latches
degraded mode (`CfdEngine.sol#L1364-L1367`), and every opening commitOrder reverts with
OrderRouter__DegradedMode until the owner calls clearDegradedMode, which requires E >= L again through
recapitalization or the over-admitted position closing. Every step is permissionless, and both positions can
belong to one actor. The smart contract is unable to operate due to lack of token funds.
