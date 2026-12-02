# Closing one leg of a zero-carry hedged pair latches degraded mode and freezes matured junior LP deposits

- id: `hedged-pair-close-latches-degraded-mode`
- finding: IMM-SC-HIGH-97590 (primary report #97590, @tchoupilou)
- severity: high
- impact: Temporary freezing of funds for at least 24 hours
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97590-sc-high-fully-margined-hedged-pair-lets-any-trader-latch-degraded-mode-and-freeze-lp-deposits-and-trader-margin
- forge test in the submission: yes

## Description

CfdEngine latches degradedMode when a close or liquidation leaves effective assets E (pool assets net of
trader claims) below the maximum liability L (SECURITY.md#L339-L340). While degraded, LP epoch settlement,
including deposit activation, is blocked (ACCOUNTING_SPEC.md#L1224-L1229), so a matured LP deposit
escrowed in TrancheVault can only leave through a cancel path.

_enterDegradedModeIfInsolvent compares E with L = max(longMaxProfit, shortMaxProfit)
(CfdEngine.sol#L1351-L1368, CfdEngine.sol#L1043-L1049). Carry accrues on max(maxProfit - margin, 0)
(PositionRiskAccountingLib.sol#L48-L53), which is zero for a leg margined to its full maximum profit.
_settleLpEpoch first calls _requireWithdrawalsLive, which reverts in degraded mode (HousePool.sol#L832,
HousePool.sol#L1864-L1869). cancelPendingDeposit releases a matured junior request only on rejection, a
projected terminal wipe or senior impairment (TrancheVault.sol#L851-L860).

However, L keeps the losing leg of a hedged pair at its full maximum profit while that leg's loss is not cash,
and cancelPendingDeposit has no degraded-mode exit. A trader opens a fully margined LONG and SHORT
from two accounts at zero carry, waits for a basket move of about 1.5%, and closes only the winning leg; its
cash payout drops E below L and latches degraded mode although no position is underwater.

The losing leg costs no carry, so the trader holds the latch at will. Every LP epoch settlement reverts, and a
matured junior deposit (100,000 USDG in the reproduced scenario) can neither activate nor be cancelled; it
was still in escrow after 30 days. Clearing is owner-only and requires E >= L (CfdEngine.sol#L658-L667),
which returns only through an owner recapitalization of the gap (6,558.26 USDG) or the trader closing the
second leg. Senior depositors can cancel once the owner applies the LP settlement hold. The result is
temporary freezing of funds for at least 24 hours.
