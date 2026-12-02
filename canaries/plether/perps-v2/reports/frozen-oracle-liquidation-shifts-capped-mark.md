# Frozen-oracle liquidation applies the SHORT-adverse shift to the capped stored mark, liquidating solvent SHORTs at freeze start

- id: `frozen-oracle-liquidation-shifts-capped-mark`
- finding: IMM-SC-MED-99422 (primary report #99422, @nemveer)
- severity: medium
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99422-sc-medium-med-10-fix-misses-frozen-liquidations-a-capped-short-can-be-liquidated-while-solvent
- forge test in the submission: yes

## Description

Liquidation pricing retains the pre-cap basket price so the side-adverse shift applies before the 2.00 cap
(`PletherOracle.sol#L531-L543`), so a raw live 2.10 still yields 2.00 for a SHORT. CfdEngine.updateMarkPrice
stores only the clamped mark (`CfdEngine.sol#L1475-L1476`). During the weekly oracle freeze,
_frozenBasket prices from engine.lastMarkPrice() with a synthetic confidence (`PletherOracle.sol#L729-
L743`).

Both liquidation APIs, however, then apply the SHORT-adverse shift to this already capped value, and at
release settings a stored 2.00 mark becomes 1.9995. A SHORT that live liquidation rejects as solvent
becomes liquidatable at freeze start with no new price and no change to the position, and stays liquidatable
while the stored mark passes the frozen freshness limit.

Any account can then liquidate it through the single or batch path with an empty price payload. The raw
basket must sit above the cap, roughly double its base level, at the last update before the freeze, and the
SHORT's equity must lie within about 0.024% of notional above the 3% market-closure requirement. In the
reported case, equity falls from 60,400 to 59,900 USDG against a requirement of about 59,985 USDG. The
trader ends 2,490 USDG, about 0.12% of notional, below holding at the capped mark, with 995 USDG paid
to the liquidating account and 1,495 USDG kept by the pool. The trader keeps the remaining equity, but the
loss is realized at liquidation and cannot be recovered, so funds of a solvent user pass to the liquidating
account and the pool.

Severity note. The project accepted the report as an incomplete correction of audit finding Cecuro MED-10,
rated Medium, which concerned the same shift applied to a capped price on live liquidations; the residual sits
only in the narrower frozen branch. It also stated that the price discrepancy is capped by configuration at 2.5
bps of notional, that only SHORTs in a thin equity band just above the 3% requirement change eligibility, and
that the trader's total cost is bounded at about 0.125% of notional while the remaining equity is retained.
