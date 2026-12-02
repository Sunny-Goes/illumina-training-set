# setTerminalNavBook wiring does not check the size quantum its documentation promises

- id: `insight-97644`
- finding: IMM-SC-INSIGHT-97644 (primary report #97644, @W3B_SR_0xki)
- severity: informational
- impact: —
- asset: https://github.com/immunefi-team/audit-comp-plether/tree/a82d4fefb02768e5b3bddcc97dee371eee24fea8/packages/perps/src
- submission: https://reports.immunefi.com/plether/97644-sc-insight-setterminalnavbook-does-not-validate-the-book-s-size-quantum-contrary-to-its-natspec-and-security-md
- forge test in the submission: yes

## Description

The NatSpec at CfdEngine.sol#L402-L425 promises the canonical 100-token size quantum, but
setTerminalNavBook relies solely on validateEngineBinding(), which checks the engine binding, CAP_PRICE
and an empty book and never reads SIZE_QUANTUM(). A non-canonical book therefore wires silently, and
because the owner-only setter runs once with no replacement path, any terminalNavSnapshot()
reconciliation failure it causes once positions exist could not be repaired, an operator misconfiguration risk
with no attacker-reachable loss.
