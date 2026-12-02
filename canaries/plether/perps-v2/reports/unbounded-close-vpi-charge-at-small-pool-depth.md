# Unbounded close VPI charge at small positive pool depth empties healthy minority- side accounts

- id: `unbounded-close-vpi-charge-at-small-pool-depth`
- finding: IMM-SC-HIGH-97903 (primary report #97903, @Nyko)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97903-sc-high-close-vpi-is-unbounded-at-small-nonzero-net-pool-depth-a-healthy-close-or-keeper-triggered-stop-loss-loses-the-whole-account-balance-in-degraded-mode
- forge test in the submission: yes

## Description

Open and close VPI derives from the skew cost C(S) = 0.5 * k * S^2 / D (CfdMath.sol#L96-L107), where
economic depth D is pool assets net of trader claims (SECURITY.md#L391). Protective closes and liquidations
stay available, and a zero-depth close creates no fresh VPI charge (ACCOUNTING_SPEC.md#L665-L669).

CloseAccountingLib skips VPI only when poolDepthAssets == 0 and otherwise applies the full calculateVPI
result (CloseAccountingLib.sol#L105-L111); the clamp that follows bounds only negative VPI
(CloseAccountingLib.sol#L116-L118). A full close takes the charge from free settlement, released reserves
and margin, and committed order margin, then waives the rest (CfdEnginePlanLib.sol#L1111-L1133). In
degraded mode, validateWithdraw blocks withdrawals from accounts with a live position
(CfdEngineSettlementSidecar.sol#L274-L276).

However, the cost divides by D with no upper bound (CfdMath.sol#L134-L138) and nothing floors a small
positive D, so the charge jumps from zero at D == 0 to many times notional just above it. Winner payouts are
paid while they fit in cash (CfdEngine.sol#L849-L850), so a winning-side trader in degraded mode sizes paid
closes to leave D at a few dozen USDG (71.86 USDG in the reproduced scenario).

A healthy minority position that then closes, or whose stop-loss a keeper triggers, is charged against that
depth (1,260,082 USDG on a 48,000 USDG notional) and loses its entire 84,988 USDG balance to the pool,
including idle funds it cannot withdraw. The precondition is degraded mode with a pool nearly drained by
paid winners, after a basket round trip above about 1.0 price unit. With a finite maxActionChargeAssets the
account is not swept, but cancel, close, withdraw and liquidation revert (25 hours measured) until the owner
recapitalizes. The result is temporary freezing of funds for at least 24 hours.
