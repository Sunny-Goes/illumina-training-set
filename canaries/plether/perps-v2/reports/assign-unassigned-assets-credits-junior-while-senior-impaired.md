# assignUnassignedAssets credits junior principal while the senior tranche is below its high-water mark

- id: `assign-unassigned-assets-credits-junior-while-senior-impaired`
- finding: IMM-SC-LOW-99470 (primary report #99470, @Web3Vinay)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/blob/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src/HousePool.sol
- submission: https://reports.immunefi.com/plether/99470-sc-low-assignunassignedassets-false-has-no-senior-impairment-gate-so-a-routine-owner-call-lets-junior-capital-in-and-out-while-senior-is-still-below-its-high-water-mark
- forge test in the submission: yes

## Description

The tranche waterfall restores senior impairment before junior extracts value, and the ordinary deposit gate
refuses entries while senior principal is below its high-water mark (HousePoolTrancheGateLib.sol#L36-L38),
while the owner-only assignUnassignedAssets moves ownerless value into a chosen tranche.

However, its junior branch adds the amount to juniorPrincipal with no impairment check
(HousePool.sol#L698-L700), and unassigned assets survive a trader profit that wipes junior and impairs
senior.

Junior capital then becomes active while senior is impaired: the assignee can redeem ~59,987.64 USDG
while senior stays below its mark, or mark round trips shift value between tranches by settlement timing, up
to min(U, HWM − S), ~14,000 USDG in the demonstrated case. A tighter production maxSeniorShareBps
shrinks the exit variant only. No value leaves the pool, but the senior-before-junior priority is not delivered.
