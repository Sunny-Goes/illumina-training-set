# Oracle rotation drops per-feed timestamp watermarks, letting a regressed signed basket trigger a victim's stop-loss

- id: `oracle-rotation-drops-feed-timestamp-watermarks`
- finding: IMM-SC-CRITICAL-98014 (primary report #98014, @TaiChi_Audit_Group)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98014-sc-critical-oracle-rotation-resets-accepted-per-feed-watermarks
- forge test in the submission: yes

## Description

PletherOracle accepts a signed six-feed basket only after checking, among other rules, "per-feed publish-
time ordering" (SECURITY.md#L689-L690): every component must be at least as new as the last price
accepted for that feed, or the update reverts with PletherOracle__FeedTimeOutOfOrder. Governance
replaces the router's oracle through a documented propose/finalize rotation behind a 72-hour timelock
(OrderRouterAdmin.sol#L184-L204).

On finalization, applyOracleConfig reads the active oracle's six policy fields, applies them to the candidate
and checks that they match (OrderLiquidationBatchLogic.sol#L518-L529). The per-feed check and the
basket-level ordering checks of the live path all run only when the oracle-local flag hasAcceptedBasket is
true (PletherOracle.sol#L776-L794):

  for (uint256 i; i < len; ++i) {
      uint256 feedTime = feeds[i].price.publishTime;
      if (hasAcceptedBasket && feedTime < _acceptedPrices[i].publishTime) {
          revert PletherOracle__FeedTimeOutOfOrder(pythFeedIds[i], feedTime,
  _acceptedPrices[i].publishTime);
      }

The only check that spans instances, in _snapshotFromBasket, compares the basket's publishTime with
engine.lastMarkTime() (PletherOracle.sol#L892-L896), and that publishTime is the newest component's
timestamp (PletherOracle.sol#L874).

However, the rotation does not carry hasAcceptedBasket, _acceptedPrices or _acceptedBasket to the
candidate. The new oracle starts with no watermarks and skips the per-feed check until it accepts its first
basket, so one fresh component masks five components that regress behind the timestamps the old oracle
enforced.

After a routine rotation, an attacker submits a signed basket that mixes one newer component with five
older ones, the same payload the pre-rotation oracle rejected. The fresh oracle accepts it and produces a
regressed mark of 0.97668281 against an honest 0.97668761, crossing a victim's stop-loss at 0.97668500.
triggerPositionProtection refreshes the mark with the caller's update data and processes the trigger in
the same call (PositionProtectionBook.sol#L371-L379): the attacker receives the victim's reserved 0.20
USDG trigger bounty, and a binding full-position close is queued at a price the honest oracle never
produced. Neither the bounty transfer nor the queued close can be reversed by the victim or by a later
honest update. The same regressed basket also reaches liquidation: a position that is solvent at the honest
liquidation price of 0.97667333 is liquidated at the mixed price of 0.97667206, and the attacker withdraws a
48.833603 USDG keeper share funded by the victim. The attack needs a governance rotation and the
attacker's basket to be the first one the new oracle accepts. The outcome is direct theft of user funds,
whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. Precondition: a victim has an armed stop-loss, and the active oracle has accepted a basket that sets
      per-feed watermarks.

  2. Governance proposes and finalizes a routine oracle rotation, installing a candidate with no accepted-
      price state.

  3. Submit a signed basket with one newer component and five older than the prior watermarks, the
      payload the old oracle rejected with PletherOracle__FeedTimeOutOfOrder.

  4. The fresh oracle skips per-feed checks and accepts it because its newest component postdates the
      Engine mark, giving 0.97668281 instead of 0.97668761.

  5. The regressed mark crosses the victim's stop-loss at 0.97668500, which the honest mark does not
      reach.

  6. Call triggerPositionProtection(), which closes the victim's full position and credits the attacker the
      victim's reserved trigger bounty.
