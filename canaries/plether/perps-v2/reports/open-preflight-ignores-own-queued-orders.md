# Commit-time open preflight checks increases against the live position, ignoring the account's own queued orders

- id: `open-preflight-ignores-own-queued-orders`
- finding: IMM-SC-LOW-98170 (primary report #98170, @d4rkp3n)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98170-sc-low-commit-time-open-preflight-ignores-the-account-s-own-queued-opens-causing-false-rejections-of-valid-increases-and-false-acceptances-that-forfeit-the-execution-bounty
- forge test in the submission: yes

## Description

The commit-time preflight rejects predictably invalid opens before a bounty is reserved, and
_validatedOpenBounty projects the account's position through its earlier queued orders with
_queuedPosition (`OrderLiquidationBatchLogic.sol#L423-L432`). However, it uses only the projected side,
while the initial-margin, skew and solvency checks run through previewOpenRevertCode against the live
position, margin and open interest. A same-side increase queued behind the trader's own pending open is
misjudged both ways: a valid scale-in is rejected unless it carries standalone margin (20 USDG instead of 2
USDG in the demonstrated case), locking excess capital until execution, and an increase that will fail on
skew or solvency is admitted. That order then fails terminally at execution, margin is returned, and its
reserved bounty, at most 0.20 USDG, goes to the executor. Only the account owner's own commits create
the condition: the contract fails to deliver its promised commit-time screening, but doesn't lose value.
