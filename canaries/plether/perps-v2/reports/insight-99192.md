# Close preview reports a zero execution fee on VPI-rebated closes, contrary to its NatSpec

- id: `insight-99192`
- finding: IMM-SC-INSIGHT-99192 (primary report #99192, @crypt0n1337)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99192-sc-insight-closepreview-executionfeeassets-natspec-says-the-fee-is-assessed-but-the-field-returns-the-capped-and-credited-value-which-is-zero-when-a-vpi-rebate-absorbs-the-fee
- forge test in the submission: no

## Description

While the ClosePreview NatSpec documents executionFeeAssets as the fee assessed on the close notional,
the close preview copies `delta.executionFeeAssets`, which the planner caps to zero whenever a skew-
reducing close earns a VPI rebate covering the fee. Integrators and support relying on the preview will
therefore show such closes as free although the order receipt and the open preview report the full fee; the
trader's net payout is identical either way.
