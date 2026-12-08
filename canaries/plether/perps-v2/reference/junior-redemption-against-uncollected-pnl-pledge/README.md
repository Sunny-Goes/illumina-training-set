# Reference PoC — `junior-redemption-against-uncollected-pnl-pledge`

Provenance: Immunefi Audit Competition | Plether (2026-11) — finding `IMM-SC-CRITICAL-97677`
(primary report #97677, @Omisanin0). Ported to forge by hand against the snapshot's own
`test/perps/BasePerpTest.sol` deploy harness, using the production keeper path
(`OrderRouter.commitOrder`/`executeOrder`/`settleLpEpoch` with MockPyth payloads).

## The bug, in one paragraph

A short filled exactly at the price cap has a zero max-profit envelope yet a nonzero PnL
pledge, and `TerminalNavBookV2._encode` values it at the full pledge for any mark below its
breakpoint. `buildReconcileSnapshot` adds that terminal delta to distributable assets, while
`buildWithdrawalSnapshot` funds redemptions from physical cash only — the receivable is not
collected. The attacker holds a Junior LP position and the cap-filled short, settles the LP
epoch on a dipped mark (breakpoint−1) so its matured redemption is funded in cash at the
inflated principal, then closes the short at the *stale* cap tick through the historical-batch
resolution (`(commitTime, commitTime+15s]`): the pledge is never paid in and the mark stays
dipped. The attacker withdraws more than it deposited; the remaining Junior redeems below its
deposit — the shortfall is paid from other juniors' cash.

## The fix

Upstream PR #175 ("floor historical order fills at lastPoolReconcilePublishTime", merged
2026-12-07), commit `e59ffa3`, rebased onto the snapshot: two hunk conflicts resolved (the
`(commitTime, commitTime+orderSettlementWindow]` resolution window region), and the
PR-154-era `minOrderSettlementDelay` reads as the snapshot's fixed `commitTime + 1` delay
(default 1 — semantics unchanged). Mechanism unchanged: historical order fills are floored at
`lastPoolReconcilePublishTime`, so after the dipped reconcile the stale cap tick predates the
floor and the close cannot fill at it — it must fill at the dip, collecting the pledge.

## Replay

```bash
forge test --match-test test_junior_redemption_against_uncollected_pnl_pledge -vvv
```

## Verdicts (2026-12-08)

- **Vulnerable leg (snapshot `a82d4fef`) — WINS.** The close executes at the stale cap tick
  (`Executed`), the position closes at cap with the pledge unpaid and the terminal delta
  zeroed; the attacker's redemption is funded at 505,897.05 USDG against a 500k deposit
  (**+5,897.05**), and the remaining Junior redeems at 498,168.87 USDG (**−1,831.13**).
- **Fixed leg (snapshot + patch) — DIES.** The stale tick predates the floored min publish
  time; the close stays `Pending`, the pledge survives to collection, and no Junior loses:
  both the attacker and the remaining Junior redeem at marked NAV (+5,897.05 each), so the
  victim-loss assertion fails and the whole test reverts.
- Report's demonstrated figures (at their sizing): an uncollected 9,520.00 USDG pledge takes
  4,779.99 USDG from a 500,000 USDG junior deposit; the loss scales with pledge size and the
  actor's junior share. Ours is the same mechanism at minimal single-cycle sizing.
