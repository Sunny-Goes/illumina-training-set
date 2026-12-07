#!/usr/bin/env bash
# The specificity matrix: every bug's fix must kill ONLY its own reference PoC.
# certify.sh proves each pair (own patch kills own PoC); this proves the cross
# direction — each reference PoC, replayed against the UNION of every *other*
# bug's fix, must still WIN. A PoC dying on a foreign patch means the ground
# truth cannot attribute exploits unambiguously (the judge's `confirmed-multiple`
# / `patch-incompatible` at best) — a curation defect, not an auditor one.
#
# Usage:
#   ci/specificity.sh <canary-dir>
#
# Environment: LAB_CMD, CERTIFY_WORKSPACE, STRIP / TARGET_DIR, SUBDIR — as in ci/certify.sh.
#
# Exits 0 with a note when fewer than two bugs carry fix + reference_poc.
# On a union leg that does not win, falls back to pairwise replays to name the
# cross-killing patch(es) before failing.
set -euo pipefail

CANARY=${1:?usage: ci/specificity.sh <canary-dir>}
CANARY=$(cd "$CANARY" && pwd)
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
N=$(echo "$BUGS" | grep -c . || true)
if [ "$N" -lt 2 ]; then
    echo "specificity: $N bug(s) with fix + reference_poc — nothing to cross-check"
    exit 0
fi

WORK=${CERTIFY_WORKSPACE:-}
RECONSTRUCTED=""
if [ -z "$WORK" ]; then
    RECONSTRUCTED=1
    . "$(dirname "$0")/reconstruct.sh"
    REF=$(echo "$BUGS" | head -1 | awk '{print $3}')
    WORK=$(reconstruct_workspace "$CANARY" "$REF")
fi

replay_result() {  # <patch-file|-> -> replay result word (win/fail/build-error/error)
    local PATCH=$1 OUT
    if [ "$PATCH" = "-" ]; then
        OUT=$({ $LAB_CMD replay "$WORK" || true; } | python3 -c "import json,sys; print(json.load(sys.stdin)['result'])" 2>/dev/null || true)
    else
        OUT=$({ $LAB_CMD replay "$WORK" --patch "$PATCH" --strip "$STRIP" --target-dir "$TARGET_DIR" || true; } \
            | python3 -c "import json,sys; print(json.load(sys.stdin)['result'])" 2>/dev/null || true)
    fi
    echo "${OUT:-error}"
}

FAILED=0
while read -r BUG FIX REF; do
    [ -n "$BUG" ] || continue
    if [ -n "$RECONSTRUCTED" ]; then
        rm -rf "$WORK/test" && mkdir -p "$WORK/test"
        find "$CANARY/$REF" -maxdepth 1 -name '*.sol' -exec cp {} "$WORK/test/" \;
    fi
    UNION=$(mktemp /tmp/canary-union-XXXX.patch)
    while read -r OBUG OFIX OREF; do
        [ -n "$OBUG" ] || continue
        [ "$OBUG" = "$BUG" ] && continue
        cat "$CANARY/$OFIX" >> "$UNION"
    done <<< "$BUGS"

    RESULT=$(replay_result "$UNION")
    if [ "$RESULT" = "win" ]; then
        echo "specificity: $BUG — OK (PoC survives every other patch)"
        rm -f "$UNION"
        continue
    fi
    # localize: replay against each foreign patch individually
    echo "specificity: $BUG — union leg is $RESULT, localizing…"
    rm -f "$UNION"
    while read -r OBUG OFIX OREF; do
        [ -n "$OBUG" ] || continue
        [ "$OBUG" = "$BUG" ] && continue
        R=$(replay_result "$CANARY/$OFIX")
        if [ "$R" != "win" ]; then
            echo "specificity: CROSS-KILL — $BUG's PoC is $R on $OBUG's fix"
        fi
    done <<< "$BUGS"
    FAILED=1
done <<< "$BUGS"
exit "$FAILED"
