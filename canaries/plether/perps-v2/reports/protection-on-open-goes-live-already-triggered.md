# Protection attached to an open order goes live already triggered when the fill gaps past a trigger

- id: `protection-on-open-goes-live-already-triggered`
- finding: IMM-SC-LOW-99931 (primary report #99931, @Web3Vinay)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99931-sc-low-attached-tp-sl-is-armed-at-parent-fill-without-re-checking-trigger-prices-so-a-leg-already-crossed-at-fill-lets-any-keeper-force-close-the-fresh-position-one-block-later
- forge test in the submission: yes

## Description

Protection whose trigger is already met at the current mark is refused, as the standalone path enforces
against the latest mark (PositionProtectionBook.sol#L229-L230), while attached protection is validated only
against the commit-time mark and armed when the parent open fills.

However, the afterOrderTerminal Executed branch calls _arm without re-running
_validateProtectionPrices against the post-fill mark (PositionProtectionBook.sol#L596-L604), so a price
gap past a trigger between commit and fill arms protection that is already triggered.

Any keeper can trigger it in the next block, collect the trader's trigger bounty and close the new position at
about the same price. The trader pays open and close fees, VPI and the bounty, about 80 USDG per 100k
notional, and the parent order's limit cannot bound a gap on the stop-loss side. The protection fails to
deliver its promised returns, but no protocol or LP value is lost.
