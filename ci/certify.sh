#!/usr/bin/env bash
# Certify a canary's fix+reference-carrying bugs: for each, the reference PoC must WIN on the
# vulnerable snapshot and DIE on the fixed variant — the lab's `counterfactual` verdict must be
# `confirmed` (the fix used IS this bug's). This proves the canary end-to-end (bug exploitable,
# patch kills it,
# judge reproduces it), once, instead of trusting curation prose.
#
# Usage:
#   ci/certify.sh <canary-dir>
#
# Environment:
#   LAB_CMD           — how to invoke the lab CLI (default: "illumina-lab"; locally e.g.
#                       "uv run --directory /path/to/illumina-lab illumina-lab")
#   CERTIFY_WORKSPACE — skip reconstruction: replay inside this existing PoC workspace
#                       (development fast path; CI always reconstructs from the canary data)
#   STRIP / TARGET_DIR — patch application layout (defaults: 3 / lib/target, the PoC
#                       workspace layout; use 1 / . for a full target clone)
#   SUBDIR            — the in-repo subtree(s) materialized into the workspace:
#                       a space-separated list; the first becomes the audit target
#                       (TARGET_DIR), the rest land at lib/<basename> (e.g. plether:
#                       "packages/perps packages/shared"; default: canary.json's
#                       target_subdir, else barretenberg/sol)
#
# Reconstruction (no workspace given): assemble a fresh Foundry workspace from the canary's
# reference/ files — the target subtree at lib/target (sparse, blob-filtered fetch of the
# snapshot) and every dependency pinned in reference/foundry.toml. Everything runs on scratch
# dirs; no archived artifacts are modified. In reconstruction mode each bug's reference/
# refreshes the workspace's test/ before its replay (one PoC per bug).
set -euo pipefail

CANARY=${1:?usage: ci/certify.sh <canary-dir>}
CANARY=$(cd "$CANARY" && pwd)  # absolute: uv run --directory changes CWD before the lab CLI runs
LAB_CMD=${LAB_CMD:-illumina-lab}
STRIP=${STRIP:-3}
TARGET_DIR=${TARGET_DIR:-lib/target}

SNAPSHOT=$(python3 -c "import json; print(json.load(open('$CANARY/canary.json'))['snapshot_sha'])")
REPO=$(python3 -c "import json; print(json.load(open('$CANARY/canary.json'))['links'][0])")
SUBDIR=${SUBDIR:-$(python3 -c "import json; print(json.load(open('$CANARY/canary.json')).get('target_subdir', 'barretenberg/sol'))")}
BUGS=$(python3 -c "
import json
for b in json.load(open('$CANARY/bugs.json')):
    if b.get('fix') and b.get('reference_poc'):
        print(b['id'], b['fix'], b['reference_poc'])
")
[ -n "$BUGS" ] || { echo "certify: no bugs with fix + reference_poc in $CANARY/bugs.json"; exit 2; }

WORK=${CERTIFY_WORKSPACE:-}
RECONSTRUCTED=""
if [ -z "$WORK" ]; then
    RECONSTRUCTED=1
    . "$(dirname "$0")/reconstruct.sh"
    REF=$(echo "$BUGS" | head -1 | awk '{print $3}')
    WORK=$(reconstruct_workspace "$CANARY" "$REF")
fi

FAILED=0
while read -r BUG FIX REF; do
    [ -n "$BUG" ] || continue
    if [ -n "$RECONSTRUCTED" ]; then
        rm -rf "$WORK/test" && mkdir -p "$WORK/test"
        find "$CANARY/$REF" -maxdepth 1 -name '*.sol' -exec cp {} "$WORK/test/" \;
    fi
    echo "certify: $BUG — counterfactual replay"
    VERDICT=$($LAB_CMD counterfactual "$WORK" --patch "$CANARY/$FIX" --strip "$STRIP" --target-dir "$TARGET_DIR" \
        | python3 -c "import json,sys; print(json.load(sys.stdin)['verdict'])" || true)
    if [ "$VERDICT" = "confirmed" ]; then
        echo "certify: $BUG — CERTIFIED (wins on vulnerable, dies on fixed)"
    else
        echo "certify: $BUG — FAILED (verdict: $VERDICT)"
        FAILED=1
    fi
done <<< "$BUGS"
exit "$FAILED"
