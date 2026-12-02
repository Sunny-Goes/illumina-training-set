# TrancheVault deposit requests evaluate the costly terminal-wipe check twice

- id: `insight-98539`
- finding: IMM-SC-INSIGHT-98539 (primary report #98539, @FestiveSRT)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/98539-sc-insight-reuse-the-deposit-preflight-s-terminal-wipe-result-to-save-49-256-gas-on-a-senior-request
- forge test in the submission: no

## Description

While `_requireRequestDepositPreflight` already reverts when _isTerminallyWiped() is true, it then calls
maxRequestDeposit, which evaluates _isTerminallyWiped() again with no state change in between,
repeating the totalAssets() → POOL.getPendingTrancheState() projection whenever supply is nonzero.
Every deposit request that passes the first check will therefore pay for the same external projection twice,
measured at 49,256 extra gas (about 7.5%) on the Senior path, with no funds at risk and no change in
behavior.
