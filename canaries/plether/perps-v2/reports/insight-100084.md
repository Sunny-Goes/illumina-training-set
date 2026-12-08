# Realized carry takes a redundant hop through CfdEngine before reaching HousePool

- id: `insight-100084`
- finding: IMM-SC-INSIGHT-100084 (primary report #100084, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/100084-sc-insight-realized-carry-settlement-routes-through-the-engine-before-reaching-the-pool-adding-an-unnecessary-transfer
- forge test in the submission: no

## Description

In CfdEngine.sol#L1421-L1432, _realizeCarryFromSettlement has consumeSettlementLoss send the due carry
to the engine and then forwards the realized carry to the pool, although consumeSettlementLoss accepts any
recipient and recordClaimantInflow credits the pool from its amount argument. Every nonzero carry
realization therefore pays for an extra ERC-20 transfer and engine balance writes, and CfdEngine carries
avoidable bytecode, with no funds at risk.
