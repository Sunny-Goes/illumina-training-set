# Skew-reducing closes net the VPI rebate against the protocol execution fee instead of funding it from LP assets

- id: `close-vpi-rebate-netted-against-execution-fee`
- finding: IMM-SC-MED-97748 (primary report #97748, @vortez)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97748-sc-medium-vpi-rebate-is-netted-against-the-protocol-execution-fee-on-skew-reducing-closes-so-the-treasury-loses-up-to-the-entire-close-fee-griefing-damage-to-the-protocol
- forge test in the submission: yes

## Description

The whitepaper assigns the execution fee to the treasury and has a VPI rebate reduce LP pool assets
(`WHITEPAPER.md#L410-L412`), and the open path passes the full fee to _settleProtocolFeeTopUp, which tops
the treasury up from the pool (`CfdEngineSettlementSidecar.sol#L498`).

On the close path, however, _planCloseActionSettlement folds the negative vpiDeltaAssets into
actionNetAssets together with the execution fee, then caps delta.executionFeeAssets and
actionProtocolFeeCreditedAssets to executionFeeEligibleAssets, which is built only from withheld and
collected charges (`CfdEnginePlanLib.sol#L1041-L1073`). The rebate therefore shrinks the fee itself, and no
pool top-up is planned for the difference. When the rebate equals or exceeds the fee, the eligible amount is
zero and the treasury receives nothing.

Every skew-reducing close will short the treasury by min(executionFee, vpiRebate), bounded at 4 bps of
closed notional at release parameters, while the trader's net cost stays the same. On a 400,000 USD close
the treasury is credited 0 instead of 160 USDG, and when the rebate is smaller than the fee the treasury is
short by exactly the rebate. No user funds are lost and the value stays with LPs in the HousePool, but the
loss of protocol fee revenue recurs on every such close for the life of the deployment, a griefing outcome
with no profit motive but damage to the protocol.
