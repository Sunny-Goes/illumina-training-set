# Order batch loop repeats external nextExecuteId and maxPruneOrdersPerCall reads within each iteration

- id: `insight-97723`
- finding: IMM-SC-INSIGHT-97723 (primary report #97723, @magtentic)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97723-sc-insight-caching-loop-boundaries-and-host-state-eliminates-redundant-staticcalls-in-batch-execution-loop-saving-56-gas
- forge test in the submission: yes

## Description

In the executeOrderBatch loop at OrderRouterExecutionSidecar.sol#L246-L270, host is the router itself, yet
each iteration calls host.nextExecuteId() three times and each terminal-prune pass re-reads
host.maxPruneOrdersPerCall(), although neither value changes within the iteration. Each redundant read is
a real external static call, so keepers pay more gas per batch and clear fewer orders per call, which can
slow order and stop-loss execution in volatile markets without any loss of funds.
