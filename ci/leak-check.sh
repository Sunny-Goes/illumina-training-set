#!/usr/bin/env bash
# Leak check (D8): prove the ground truth is unreachable by the detector.
#
# Fetches exactly the tree the engine reads — the canary's snapshot, sparse —
# and greps it for ground-truth markers: every bug id in bugs.json, Immunefi
# finding ids (IMM-SC-…), report numbers carried in the bugs' `source` fields,
# and the training-set / past-audits vocabulary. The snapshot predating the
# findings makes hits impossible by construction; this grep proves it stays so.
# Any hit is a leak and fails the check.
#
# Usage:
#   ci/leak-check.sh <canary-dir>
#
# Environment:
#   SPARSE — the subtrees the detector fetches (default: canary.json's
#            target_subdir, else barretenberg/sol; plether: "packages/perps packages/shared")
set -euo pipefail

CANARY=${1:?usage: ci/leak-check.sh <canary-dir>}
CANARY=$(cd "$CANARY" && pwd)

SNAPSHOT=$(python3 -c "import json; print(json.load(open('$CANARY/canary.json'))['snapshot_sha'])")
REPO=$(python3 -c "import json; print(json.load(open('$CANARY/canary.json'))['links'][0])")
SPARSE=${SPARSE:-$(python3 -c "import json; print(json.load(open('$CANARY/canary.json')).get('target_subdir', 'barretenberg/sol'))")}

PATTERNS=$(mktemp /tmp/leak-patterns-XXXX)
python3 - "$CANARY/bugs.json" > "$PATTERNS" <<'EOF'
import json, re, sys
bugs = json.load(open(sys.argv[1]))
out = set()
for b in bugs:
    if b.get("id"):
        out.add(b["id"])
    src = b.get("source", "")
    out.update(re.findall(r"IMM-SC-[A-Z]+-\d+", src))
    out.update(re.findall(r"#(\d{5,6})\b", src))
print("\n".join(sorted(out)))
EOF
echo "Past-Audit-Competitions" >> "$PATTERNS"
echo "past-audit" >> "$PATTERNS"

TREE=$(mktemp -d /tmp/leak-tree-XXXX)
git init -q "$TREE"
git -C "$TREE" remote add origin "$REPO"
git -C "$TREE" sparse-checkout set $SPARSE
git -C "$TREE" fetch -q --depth=1 --filter=blob:none origin "$SNAPSHOT"
git -C "$TREE" checkout -q --detach FETCH_HEAD

HITS=0
while read -r PAT; do
    [ -n "$PAT" ] || continue
    # word-boundaried, fixed-string search over the fetched tree (excluding .git)
    if grep -rInFw --exclude-dir=.git -- "$PAT" "$TREE" > /tmp/leak-hits.txt 2>/dev/null; then
        echo "leak-check: LEAK — marker '$PAT' found in the detector-visible tree:"
        head -5 /tmp/leak-hits.txt
        HITS=1
    fi
done < "$PATTERNS"

if [ "$HITS" = 0 ]; then
    echo "leak-check: OK — $(grep -c . "$PATTERNS") markers, none present in $REPO@$SNAPSHOT ($SPARSE)"
fi
rm -f "$PATTERNS" /tmp/leak-hits.txt
exit "$HITS"
