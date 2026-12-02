# Withdrawal health check approves positions that are liquidatable in the same block during frozen oracle windows

- id: `withdrawal-health-check-ignores-frozen-window-liquidatability`
- finding: IMM-SC-LOW-98575 (primary report #98575, @Web3Vinay)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98575-sc-low-withdraw-guard-checks-health-at-the-neutral-cached-mark-but-frozen-window-liquidation-applies-a-side-adverse-shift-to-the-same-mark-a-withdrawal-approved-position-is-liquidatable-in-the-s
- forge test in the submission: yes

## Description

During frozen oracle windows the withdrawal guard and liquidation test equity against the same 3% floor,
and liquidation reads the cached mark through _frozenBasket, attaches a deterministic confidence
(`PletherOracle.sol#L741-L742`) and applies a side-adverse shift of about 2 bp at default settings. The
guard, however, prices the position at the neutral cached mark returned by _liveMark, with no shift
(`CfdEngineSettlementSidecar.sol#L381-L385`). A position whose equity sits within roughly 2–2.5 bp above
3% of notional therefore passes the withdrawal check and can be liquidated by any keeper in the same
block at the same cached price. The withdrawal cannot touch locked margin, so it neither causes nor
worsens the liquidation. The harm is a false "position is safe" signal to users and integrators in every frozen
window: the contract fails to deliver its promised health verdict, but doesn't lose value.
