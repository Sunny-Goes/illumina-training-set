# Rejected or refund-only epochs stay pinned at the TrancheVault controller head and hide later claims from the standard surface

- id: `insight-98187`
- finding: IMM-SC-INSIGHT-98187 (primary report #98187, @redbaron)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/98187-sc-insight-a-rejected-deposit-epoch-or-a-refund-only-redeem-epoch-stays-at-the-head-of-the-controller-s-queue-so-the-standard-erc-4626-7540-claim-surface-reports-0-and-reverts-while-a-later-epoc
- forge test in the submission: yes

## Description

The max* views at TrancheVault.sol#L1285-L1311 and the request-id-less claim calls read only
controllerDepositHead or controllerRedeemHead, but a deposit epoch rejected at zero shares or a redeem
epoch made refund-only leaves the global queue while staying at the controller's head. ERC-4626/7540
integrators then see nothing claimable, and id-less deposit claims revert, even after a later epoch settles,
until the controller claims by request id or makes a refund call, with no funds lost.
