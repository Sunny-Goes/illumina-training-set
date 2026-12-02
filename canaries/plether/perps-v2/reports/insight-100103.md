# RiskParams storage spans ten slots although seven bounded fields fit in one

- id: `insight-100103`
- finding: IMM-SC-INSIGHT-100103 (primary report #100103, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/100103-sc-insight-riskparams-occupies-ten-storage-words-though-seven-of-its-ten-fields-are-tightly-bounded-enough-to-pack-into-one
- forge test in the submission: no

## Description

While validation caps seven of the ten RiskParams fields tightly enough to share one storage word,
_activeRiskParams keeps every field in a full slot and `riskParams()` issues ten separate storage reads.
Each first read per transaction on the commit, execution, withdrawal, protection and liquidation paths will
therefore cost about 12.8k more gas than necessary, with no funds at risk.
