# Favorable mark at the first post-recapitalization LP settlement strands the recapitalization in unassignedAssets and leaves Senior impaired

- id: `post-recapitalization-settlement-strands-recapitalization`
- finding: IMM-SC-MED-99501 (primary report #99501, @Cryptor)
- severity: medium
- impact: Griefing (e.g. no profit motive for an attacker, but damage to the users or the protocol)
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/99501-sc-medium-a-temporary-favorable-mark-at-the-first-lp-settlement-after-a-recapitalization-strands-the-recapitalization-as-ownerless-value-and-leaves-senior-impaired
- forge test in the submission: yes

## Description

Reconciliation is meant to allocate a queued owner recapitalization to Senior restoration, leaving only value
with no claimant for unassignedAssets (`ACCOUNTING_SPEC.md#L642-L650`). HousePool._reconcile stores the
mark-driven plan before it applies pending claimant buckets (`HousePool.sol#L1584-L1598`);
buildReconcileSnapshot adds a positive terminal price delta to assets, and distributeRevenue uses that
surplus to restore Senior to its high-water mark first.

The recapitalization pass, however, measures the Senior gap after that restoration and sends the uncovered
remainder to unassignedAssets (`HousePoolPendingPreviewLib.sol#L124-L136`), and nothing records that
the gap was closed by marked rather than realized value. When the mark reverses, absorbLoss re-impairs
Senior with its high-water mark intact, and no path returns the recapitalization to it.

Any address can call OrderRouter.settleLpEpoch with a signed price at which open positions show a trader
loss, and an honest keeper settling at such a price causes the same result. With a 577,200-notional Long
and a 1.03523709 mark, the whole 18,489.857647 USDG recapitalization is stranded and Senior LPs exit
with 18,489.845175 USDG less; a 1.01601686 mark strands half. The stranded USDG cannot be redeemed by
any LP and blocks tranche deposits while nonzero. Recovery requires new owner funding or
assignUnassignedAssets, which mints shares to one receiver rather than restoring the holders who lost
value. Nobody profits, but Senior LPs are damaged.
