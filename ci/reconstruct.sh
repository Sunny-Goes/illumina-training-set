#!/usr/bin/env bash
# Sourced helper — rebuild a canary's PoC workspace from nothing but the canary data.
# Used by ci/certify.sh and ci/specificity.sh; not meant to be run directly.
#
# reconstruct_workspace <canary-dir> <reference-subdir>
#   env: SUBDIR (space list: first → TARGET_DIR, rest → lib/<basename>),
#        SNAPSHOT, REPO, TARGET_DIR
#   stdout: the workspace path (everything else to stderr)

reconstruct_workspace() {
    local CANARY=$1 REF=$2
    local WORK FULL SD DEST FIRST DEP DEP_NAME DEP_GIT DEP_REV DEP_VER
    WORK=$(mktemp -d /tmp/canary-reconstruct-XXXX)
    echo "reconstruct: workspace in $WORK" >&2
    cp "$CANARY/$REF/foundry.toml" "$WORK/foundry.toml"

    FULL=$(mktemp -d /tmp/canary-target-XXXX)
    git init -q "$FULL"
    git -C "$FULL" remote add origin "$REPO"
    git -C "$FULL" sparse-checkout set $SUBDIR
    git -C "$FULL" fetch -q --depth=1 --filter=blob:none origin "$SNAPSHOT"
    git -C "$FULL" checkout -q --detach FETCH_HEAD
    # SUBDIR may list several repo subtrees: the first is the audit target
    # (→ TARGET_DIR), the rest land at lib/<basename> (e.g. plether's packages/shared).
    FIRST=1
    for SD in $SUBDIR; do
        if [ "$FIRST" = 1 ]; then
            DEST="$WORK/$TARGET_DIR"
            FIRST=0
        else
            DEST="$WORK/lib/$(basename "$SD")"
        fi
        mkdir -p "$DEST"
        cp -r "$FULL/$SD/." "$DEST/"
    done

    # every dependency declared in the reference foundry.toml (forge-std, OpenZeppelin, …)
    python3 - "$WORK/foundry.toml" <<'EOF' | while read -r DEP_NAME DEP_GIT DEP_REV DEP_VER; do
import re, sys
text = open(sys.argv[1]).read()
for m in re.finditer(r'([\w.-]+)\s*=\s*\{\s*version\s*=\s*"([^"]+)",\s*git\s*=\s*"([^"]+)",\s*rev\s*=\s*"([^"]+)"', text):
    print(m.group(1), m.group(3), m.group(4), m.group(2))
EOF
        DEP="$WORK/dependencies/$DEP_NAME-$DEP_VER"
        echo "reconstruct: fetching $DEP_NAME@$DEP_VER" >&2
        git init -q "$DEP"
        git -C "$DEP" remote add origin "$DEP_GIT"
        git -C "$DEP" fetch -q --depth=1 origin "$DEP_REV"
        git -C "$DEP" checkout -q --detach FETCH_HEAD
    done

    echo "$WORK"
}
