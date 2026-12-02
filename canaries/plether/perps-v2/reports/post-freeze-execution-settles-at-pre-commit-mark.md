# An order committed live and executed after the oracle freeze settles at a mark older than its commit

- id: `post-freeze-execution-settles-at-pre-commit-mark`
- finding: IMM-SC-LOW-99602 (primary report #99602, @Web3Vinay)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99602-sc-low-a-close-committed-while-the-oracle-is-live-loses-its-mev-boundary-if-executed-after-the-freeze-and-settles-at-a-mark-published-before-its-own-committime
- forge test in the submission: yes

## Description

Delayed orders settle at the first price published after commit, enforced by the same-block and MEV-
boundary checks, while the frozen regime prices from the stored engine.lastMarkPrice() and
lastMarkTime() (PletherOracle.sol#L733-L734).

However, both checks are skipped whenever the oracle is frozen at execution time
(OrderRouterExecutionSidecar.sol#L447-L452), and the order does not record the regime at commit, so an
order committed live and executed just after a freeze settles at a mark published before its commit.

A trader can commit a close seconds before a scheduled freeze or override day and self-execute it either
side of the boundary, keeping whichever price is better. In the demonstrated case this yields 1,500.80 USDG
more per 100k notional than the post-commit price, but only 26 wei more than a close committed inside the
freeze. The guarantee is not delivered, but no value beyond the documented frozen exit is lost.
