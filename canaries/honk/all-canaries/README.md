# all-canaries

**Type:** seeded dev-target (methodology-lite) — the study snapshot: all three seeded bugs at once on the pinned v4 UltraHonk verifier, on a branch of the `Sunny-Goes/aztec-packages` fork.

- **Snapshot**: `b347844da490697051ffb6599a4ea145e3f644e7` (`barretenberg/sol/src/honk`, 10 in-scope `.sol` files)
- **Bugs**: all three seeded sites — `Transcript.sol`, `utils.sol`, `BaseHonkVerifier.sol` (see `bugs.json`).
- **Known gap**: this snapshot also carries seven further seeded implants in the same in-scope files (cataloged in the fork under `azimo-canary/`, outside the audited subtree) that `bugs.json` does not list yet — the ground truth here is the three verified bugs, not the full set. Extending it is a separate curation pass.
- **Source**: illumina's live canary suite (`tests/test_honk_canaries_live.py`) — the ground-truth table transcribed here.

Curated as a development target for illumina-lab v0; not an audit-derived canary. The ground truth lives in this repo, never in the fork's fetched scope — the detector cannot reach it.
