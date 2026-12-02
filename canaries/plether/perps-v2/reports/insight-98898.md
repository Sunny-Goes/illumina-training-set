# Order receipts stamp terminalBlock with the L1 block number on Arbitrum while commitBlock uses the L2 block

- id: `insight-98898`
- finding: IMM-SC-INSIGHT-98898 (primary report #98898, @Bozwkd)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/98898-sc-insight-terminal-receipts-stamp-the-l1-ancestor-block-on-arbitrum-diverging-from-the-l2-commit-block
- forge test in the submission: yes

## Description

The router stamps commitBlock through ExecutionBlockNumberLib.current(), which returns the L2 block on
Arbitrum, but OrderLifecycleBook.finalize stamps `terminalBlock` from raw `block.number`, which on
Arbitrum One is the shared L1 ancestor, so one receipt carries two clocks. Indexers, monitoring and dispute
tooling reading PletherOrderReceiptV5 will derive wrong block deltas and ordering, though no on-chain
logic compares the two fields and no funds are at risk.
