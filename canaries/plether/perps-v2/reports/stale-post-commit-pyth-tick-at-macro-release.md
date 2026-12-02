# Stale first post-commit Pyth tick at macro releases lets traders extract LP capital through delayed orders

- id: `stale-post-commit-pyth-tick-at-macro-release`
- finding: IMM-SC-CRITICAL-97906 (primary report #97906, @Mclovin)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97906-sc-critical-delayed-orders-fill-at-a-stale-pyth-tick-at-macro-releases-repeatable-net-profitable-lp-extraction
- forge test in the submission: yes

## Description

Plether Perps has no same-transaction market order: a trader commits a binding intent and a later
executeOrder fills it against verified Pyth data. The whitepaper presents delayed settlement as "a recognized
defense against oracle latency exploitation" (WHITEPAPER.md#L1004-L1006), and the security model states
that binding order semantics and the lack of a user cancellation path "prevent traders from turning queued
intents into free options" (SECURITY.md#L658-L659).

OrderLifecycleBook stamps each order with commitTimestamp = uint64(block.timestamp) and a deadline
equal to commit time plus the order's own executionWindowSeconds (OrderLifecycleBook.sol#L287-L295);
the router accepts any nonzero window up to the configured maximum
(OrderLiquidationBatchLogic.sol#L287-L289). At execution, _resolveHistoricalOrderBasket asks Pyth for
the unique update published after the commit second, within the 15-second orderSettlementWindow:

  uint64 minPublishTime = request.commitTime + 1;
  uint256 settlementDeadline = uint256(request.commitTime) + orderSettlementWindow;
  uint64 maxPublishTime = uint64(settlementDeadline < block.timestamp ? settlementDeadline :
  block.timestamp);
  try pyth.parsePriceFeedUpdatesUnique{value: pythFee}(
      pythUpdateData, pythFeedIds, minPublishTime, maxPublishTime
  ) returns (
      PythStructs.PriceFeed[] memory parsedFeeds

The uniqueness rule selects exactly the first tick published after the commit second, with no minimum
delay, so the fill price is set by the commit second and does not depend on the payload any executor later
supplies. The 10-bps basket confidence gate (PletherOracle.sol#L869-L873) passes a calm tick.

However, historical Pyth data shows FX feeds lagging scheduled US macro releases by one to three
seconds, so for an order committed inside the release second T the T+1 tick still carries the pre-release
price. The delay therefore does not hide the release move. At the same time, a two-second execution
window lets the order's owner read the T+2 update first: it executes its own order at T+2, which still settles
on the T+1 tick, when the move favours the position, and otherwise lets the order expire
(OrderRouterExecutionSidecar.sol#L910-L911). executeOrder has no caller restriction
(OrderRouter.sol#L240-L247).

The position opens at the pre-release price and closes a few seconds later at the post-release price, and
HousePool LPs, as counterparty, pay the move. On the replayed releases, a correctly directed round trip on a
2.4M USDG position takes roughly 2.2k–4.4k USDG from LPs per release, up to about 6.4k with a USD-wide
move, and the opportunity recurs at every scheduled release, roughly twice a month. The edge rests on two
conditions outside the contracts: Pyth FX publication lagging the release, and no keeper executing the order
inside its window. Where both hold, each completed round trip is direct theft of any user funds, whether at-
rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. The attacker funds trader margin and waits for a scheduled macro release.

  2. At the release second T, before Pyth reflects the move, the attacker calls commitOrder for an open; the
      commit needs no oracle data.

  3. executeOrder fills the open at the T+1 tick, which still carries the pre-release price, even when fresher
      post-release ticks are supplied.

  4. A few seconds later the attacker commits a full close, which fills at a post-release tick reflecting the
      move.

  5. The round trip nets the release move minus two execution fees, paid out of HousePool LP capital.

  6. The attacker repeats this at each scheduled release; the same commit placed at T+2 fills at T+3 and
      loses money.
