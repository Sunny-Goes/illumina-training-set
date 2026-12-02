# An account can let a queued open fill or void it after its pinned fill price becomes public

- id: `queued-open-fill-or-void-after-price-public`
- finding: IMM-SC-CRITICAL-99536 (primary report #99536, @deltabear)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99536-sc-critical-missing-pending-order-check-in-cfdengine-settletraderclaim-lets-an-owner-cancel-its-own-pinned-open-after-the-fill-price-is-public-leading-to-direct-theft-of-lp-funds
- forge test in the submission: yes

## Description

The order router is designed so that a queued order is not a free option. Its security specification states that
"binding order semantics and the lack of a user cancellation path prevent traders from turning queued
intents into free options" (SECURITY.md#L658-L659).

Live-market execution pins the fill price to the first Pyth tick after the order's commitment
(SECURITY.md#L647). `_resolveHistoricalOrderBasket` accepts only a unique update published in
(commitTime, commitTime + orderSettlementWindow] and no later than block.timestamp (L610-L614), so the
tick that sets a queued open's fill price is already published when the order executes.

However, the account still decides the outcome after that price is public: it can let a queued open fill, or void
it, once its pinned fill price is known. The demonstration runs one favourable case and one adverse case.

The free option that binding orders are meant to remove therefore stays in the account's hands, with the LPs
as counterparty to every fill it chooses to keep. The result is direct theft of any user funds, whether at-rest
or in-motion, other than unclaimed yield.
