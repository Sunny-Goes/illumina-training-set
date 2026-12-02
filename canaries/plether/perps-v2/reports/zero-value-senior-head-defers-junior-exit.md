# Queued zero-value Senior head defers a fundable Junior exit into the frozen fee while a new Junior LP enters

- id: `zero-value-senior-head-defers-junior-exit`
- finding: IMM-SC-CRITICAL-99756 (primary report #99756, @unineko)
- severity: critical
- impact: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/99756-sc-critical-a-zero-value-senior-head-defers-a-junior-exit-while-admitting-a-new-junior-lp
- forge test in the submission: yes

## Description

LP requests in HousePool aggregate per hourly epoch and clear in a public settlement that funds matured
Senior redemptions, then Junior redemptions, then activates deposits. Once the oracle is frozen on Friday at
22:00 UTC, a funded redemption pays a surcharge chosen by the freeze state at settlement time
(HousePool.sol#L1147-L1155), 75 bps for Junior by default (HousePool.sol#L254); only net assets leave the
tranche and the fee stays with incumbent Junior holders (SECURITY.md#L829-L832). A redemption head that
quotes zero is refunded so that it does not hold the queue.

_fundRedemptionPhase walks a vault's matured heads and refunds a head whose full quote is zero, except
when earlier shares in the same phase have already been funded; then it leaves the head queued for a
fresh settlement:

  if (fullHeadAssets == 0) {
      // A prior burn can make the next head valuable under the canonical post-burn state even when
  the
      // phase's frozen quote rounds to zero. Leave it queued for a fresh settlement rather than
  refunding it.
      if (phase.fundedShares != 0) {
          break;
      }

The early exit leaves phase.backlog set (HousePool.sol#L1026). In _settleLpEpoch, a Senior backlog skips
Junior redemption funding entirely (HousePool.sol#L878-L879), but with only one Senior epoch processed
the work-cap exit does not fire (HousePool.sol#L869-L876), so settlement goes on to activate Junior
deposits (HousePool.sol#L913-L919).

The guard exists for heads that are zero at the frozen pre-burn quote but positive after the burn. It never re-
prices, however, so a head that is still worthless after the burn, such as a one-share Senior request, is
deferred instead of refunded. That single worthless head blocks an unrelated, fully fundable Junior exit in
the same call, while the same call still admits new Junior entrants.
An actor queues a payable Senior redemption in the epoch maturing at 20:00 UTC on a Friday, then a one-
share Senior redemption and a Junior deposit in the epoch maturing at 21:00, alongside a victim's Junior
redemption. Calling settlement at 21:59:59, it funds its payable Senior head, leaves the dust head queued,
skips the victim's exit and activates its own Junior deposit. The next settlement happens after the 22:00
freeze, so the victim's exit pays the 75 bps frozen fee, which remains in Junior principal and is partly
captured by the actor's new shares when they exit after the market reopens. No privileged role is needed. In
a seed-only fork, where the victim holds almost all Junior shares, the victim receives 749,999.999986 USDG
less and the actor's 1 USDG deposit returns an extra 375,208.615977 USDG; in a recent-state fork, closer to
live conditions, the partially exiting LP loses 3,657.680495 USDG of book value and the actor gains
1,813.428647 USDG. Any additional live settlement between the stall and the freeze fully restores the victim.
Once the frozen settlement runs there is no recovery path, and the transfer is direct theft of any user funds,
whether at-rest or in-motion, other than unclaimed yield.

## Proof of concept (steps)

1. The attacker holds Senior shares and transfers one share to a second address.

  2. In the epoch maturing at 20:00 UTC on Friday, the attacker requests redemption of its payable Senior
      shares.

  3. In the epoch maturing at 21:00 UTC, it requests a one-share Senior redemption (quoting 0 USDG) and
      a Junior deposit, alongside the victim's Junior redemption request.

  4. At 21:59:59 the attacker calls settlement: the payable Senior head is funded, the dust head stays
      queued, the victim's Junior exit is skipped and the attacker's Junior deposit is activated.

  5. At or after 22:00, with the oracle frozen, the next settlement refunds the dust head and funds the
      victim's exit net of the 75 bps frozen fee.

  6. After the market reopens, the attacker redeems Junior shares whose value includes part of the
      victim's fee.
