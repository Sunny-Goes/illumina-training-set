# Commit-time open admission ignores the adverse confidence shift, so admitted opens fail and forfeit their bounty

- id: `open-admission-ignores-adverse-confidence-shift`
- finding: IMM-SC-LOW-98762 (primary report #98762, @redbaron)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98762-sc-low-commit-time-open-admission-uses-the-unshifted-mark-so-admitted-opens-fail-at-an-unchanged-price-and-forfeit-their-bounty
- forge test in the submission: yes

## Description

The Router previews each open at commit so that too-small and under-margined orders are rejected before
a keeper bounty is reserved, and it runs that preview at the unshifted engine.lastMarkPrice()
(`OrderLiquidationBatchLogic.sol#L412-L432`). Execution, however, prices the open through
_adverseOrderPrice, which moves the mark against the trader by the confidence shift
(`PletherOracle.sol#L905-L922`), and the planner re-checks the size floor and initial margin at that price. At
release parameters the engine and Router size floors coincide at 1,000 USDG, so a LONG at the minimum
size fails with POSITION_TOO_SMALL and a SHORT at the maximum accepted leverage with
INSUFFICIENT_INITIAL_MARGIN, even with the mark unchanged (demonstrated with mock, not live, Pyth
confidence). Both codes are user-invalid, so the keeper collects the reserved bounty (0.01–0.2 USDG) while
margin is refunded. No protocol or LP funds move: the contract fails to deliver its promised commit-time
rejection, but doesn't lose value.
