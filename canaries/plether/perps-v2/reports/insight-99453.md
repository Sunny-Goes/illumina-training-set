# Live-position withdrawals repeat the terminal-curve sync and a same-timestamp carry checkpoint

- id: `insight-99453`
- finding: IMM-SC-INSIGHT-99453 (primary report #99453, @Psyone)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99453-sc-insight-repeated-curve-and-carry-work-adds-51-574-gas-to-live-position-withdrawals
- forge test in the submission: yes

## Description

While _withdraw already authenticates the terminal curve, realizes carry and syncs the curve before debiting
only free settlement, which leaves the curve unchanged, `checkWithdraw` wraps validation in a second
curve-mutation pair and the sidecar repeats a same-timestamp carry checkpoint that yields zero due. Each
withdrawal from a healthy account with a live position will therefore pay about 51,574 extra gas (roughly
27%) in local measurements, with no funds lost or frozen.
