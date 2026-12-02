# TrancheVault has no recovery path for USDG or other ERC-20 tokens transferred to it directly

- id: `insight-97619`
- finding: IMM-SC-INSIGHT-97619 (primary report #97619, @Web3Vinay)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/97619-sc-insight-housepool-and-marginclearinghouse-can-recover-mistakenly-sent-tokens-but-tranchevault-has-no-rescue-path-so-usdg-or-erc-20s-sent-to-it-are-stuck-forever
- forge test in the submission: yes

## Description

TrancheVault exposes only `onlyPool` and `onlyPoolOwner` hooks and bounds every outbound transfer by
escrow or epoch counters, but, unlike HousePool.sweepExcess and MarginClearinghouse.rescueToken, it has
no function that moves an unaccounted balance. USDG or any other ERC-20 sent to a Senior or Junior
vault outside requestDeposit will stay locked permanently for the sender, the pool and governance, while LP
funds and totalAssets() remain unaffected.
