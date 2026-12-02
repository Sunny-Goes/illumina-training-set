# Open-path pool rebate is not capped at free cash after reserves, unlike the fee top- up

- id: `insight-97669`
- finding: IMM-SC-INSIGHT-97669 (primary report #97669, @Valisthea)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97669-sc-insight-harmonise-the-free-cash-floor-across-the-four-housepool-payout-callers-the-open-path-rebate-is-the-only-one-that-does-not-apply-it
- forge test in the submission: yes

## Description

The open-path rebate is checked only against total pool cash, whereas the fee top-up 13 lines later is
capped by _freePoolCashAfterLiabilityReserves, and HousePool.payOut applies no reserve check of its
own. No loss occurs under release parameters, but the rebate's margin above the reserved floor depends on
the governable vpiFactor and maxSkewRatio rather than on the code, so a parameter change could turn the
gap into a reserve underpayment.
