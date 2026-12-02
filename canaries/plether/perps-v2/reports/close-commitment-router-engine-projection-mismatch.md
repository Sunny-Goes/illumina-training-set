# Close commitment validates against the queued projection in the Router but the live position in the Engine

- id: `close-commitment-router-engine-projection-mismatch`
- finding: IMM-SC-LOW-99551 (primary report #99551, @Valisthea)
- severity: low
- impact: Contract fails to deliver promised returns, but doesn't lose value
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/99551-sc-low-close-orders-admitted-against-the-queued-position-projection-are-re-checked-by-the-engine-against-the-live-position-so-a-trader-cannot-queue-its-full-exit-behind-its-own-pending-partial-c
- forge test in the submission: yes

## Description

A close request must match the side and fit within the size of the account's queued-position projection,
which _validateCloseAdmission checks (`OrderLiquidationBatchLogic.sol#L351-L354`) before the same
commitOrder reserves the close through CloseCommitmentLib.project. That step, however, reads the live
position and treats any size other than the live size as a partial close subject to carry and health checks,
without checking side (`CloseCommitmentLib.sol#L36-L51`). With a partial close queued and the live position
under maintenance, closing the projected remainder reverts with CfdEngine__PartialCloseUnhealthy and
closing the live size with OrderRouter__SizeExceedsQueued, so no full exit can be queued when exiting
matters most; closing a queued flip position fails the same way. previewCloseAdmission runs only the Router
step and accepts these requests. The trader can retry once earlier orders execute or expire: the contract
fails to deliver its promised close admission, but doesn't lose value.
