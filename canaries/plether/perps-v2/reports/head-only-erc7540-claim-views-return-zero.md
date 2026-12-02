# Head-only ERC-7540 claim views return zero for a funded redeem claim behind a planted queue head

- id: `head-only-erc7540-claim-views-return-zero`
- finding: IMM-SC-LOW-97600 (primary report #97600, @Griffinf)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/97600-sc-low-anyone-can-plant-a-zero-value-redeem-request-under-another-lp-s-name-so-the-victim-s-erc-7540-redeem-withdraw-maxredeem-and-maxwithdraw-all-report-zero-or-revert-over-a-fully-funded-claim
- forge test in the submission: yes

## Description

TrancheVault answers the ERC-7540 claim views `maxWithdraw` and `maxRedeem` from a single request, the
one at the controller's redeem-queue head, `controllerRedeemHead`. However, a planted head takes that
position: in the demonstrated case both views return 0 while the controller's claim behind it is funded. A
caller that relies on these views is told there is nothing to claim. The contract fails to deliver promised
returns, but doesn't lose value.
