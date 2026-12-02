# FrozenCloseSpreadSettled reports frozen spread offset by a negative VPI delta as waived although LPs retain it

- id: `insight-97689`
- finding: IMM-SC-INSIGHT-97689 (primary report #97689, @crypt0n1337)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97689-sc-insight-frozenclosespreadsettled-reports-the-whole-frozen-spread-as-waived-even-when-lps-retained-part-of-it-through-the-vpi-rebate-netting
- forge test in the submission: no

## Description

On a frozen-regime close, _planCloseActionSettlement nets a negative VPI delta against the spread, but
`_recoveredFrozenSpreadAssets` adds back only a positive vpiDeltaAssets, so FrozenCloseSpreadSettled
reports the offset portion as waived, or the whole spread when, above the release vpiFactor, the net
becomes a rebate. Fund flows stay correct, but event logs and CfdEngineLens previews will understate LP
spread revenue for any off-chain accounting built on them.
