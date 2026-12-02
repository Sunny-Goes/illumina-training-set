# Repeated Junior wipe and recovery cycles grow TrancheVault share supply geometrically until the arithmetic overflows

- id: `insight-97743`
- finding: IMM-SC-INSIGHT-97743 (primary report #97743, @zaaf)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/TrancheVault.sol
- submission: https://reports.immunefi.com/plether/97743-sc-insight-tranchevault-repeated-wipe-recovery-overflows-bootstrap-share-supply
- forge test in the submission: yes

## Description

When Junior principal is wiped to zero while shares survive, `_convertToSharesUsingAssets` prices each
owner-funded recovery against the full surviving supply over a denominator of 1, but bootstrapMint adds
those shares without rebasing the stale ones, so supply grows geometrically per cycle. After enough cycles
the arithmetic will overflow and pending Junior deposits can no longer settle normally, although
redemptions stay fundable through the emergency pause path and the state requires repeated extreme
wipes plus owner recoveries.
