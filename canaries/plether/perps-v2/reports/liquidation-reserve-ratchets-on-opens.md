# Liquidation reserve ratchets up on opens and increases, trapping PnL pledge and causing early liquidations and misrouted funds

- id: `liquidation-reserve-ratchets-on-opens`
- finding: IMM-SC-MED-98795 (primary report #98795, @farismaulana)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98795-sc-medium-an-open-or-increase-never-lowers-the-liquidation-reserve-to-its-new-target-so-collateral-the-spec-defines-as-pnl-pledge-is-held-as-reserve-positions-are-liquidated-early-and-the-excess
- forge test in the submission: yes

## Description

Per the accounting spec, collateral beyond the post-open liquidation reserve target is PnL pledge, and price
movement alone never lets a liquidation charge consume it (`ACCOUNTING_SPEC.md#L805-L813`).
_planOpenReserveFunding sets the post-open reserve to that recomputed target.

However, it then clamps the reserve back up to its previous value whenever the target is lower
(`CfdEnginePlanLib.sol#L551-L555`), and the settlement sidecar only reclassifies pledge into reserve when
the reserve grows (`CfdEngineSettlementSidecar.sol#L480-L484`), while the same path releases excess VPI
rebate reserve. The liquidation reserve therefore never decreases on an open or increase, and because
health uses only pos.margin plus the trader claim, the trapped excess is invisible to the liquidation check.

In the reported case, a SHORT of 10,000 lots opened at 1.00 holds a 1,000 USDG reserve; after a 10%
favourable move, adding 12 lots at 0.90 recomputes a 901.08 USDG target but keeps 1,000, trapping 98.92
USDG. The position becomes liquidatable at equity 883.76 against maintenance 883.77, versus 982.68 with
the excess counted. Since the charge is capped at the stored reserve, a liquidated LONG pays the extra to
the keeper and LPs, while a SHORT whose loss exceeds its pledge gets it back and LPs absorb a larger
write-off. A partial reduction releases the excess on an open position, but losses realized at liquidation are
not recoverable, damaging users and the protocol through ordinary trading.
