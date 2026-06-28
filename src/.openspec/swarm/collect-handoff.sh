#!/usr/bin/env bash
# .openspec/swarm/collect-handoff.sh
#
# Walk .openspec/handoff/ and print the state of every handoff file
# (which FEATURE / TASK-ID, when it was modified, whether the agent
# declared its Status field as IN_PROGRESS / READY_FOR_REVIEW).
#
# This script is read-only. It is the human's "what's the swarm doing?"
# query. The status of record still lives in registry/tasks.yaml.
#
# Usage:
#   bash collect-handoff.sh                # all handoffs
#   bash collect-handoff.sh AUTH           # only this FEATURE
#   bash collect-handoff.sh --missing      # tasks with status=IN_PROGRESS but no handoff
#
# Dependencies: bash 3.2, python3.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HANDOFF="$ROOT/.openspec/handoff"
TASKS="$ROOT/.openspec/registry/tasks.yaml"

if [ ! -d "$HANDOFF" ]; then
  echo "✗ $HANDOFF missing" >&2
  exit 1
fi

FILTER=""
SHOW_MISSING=0
if [ "${1:-}" = "--missing" ]; then
  SHOW_MISSING=1
  shift
fi
FILTER="${1:-}"

echo ""
echo "▶ Handoff inventory under $HANDOFF"
echo ""

# parse registry for cross-reference
declare -a IN_PROGRESS_IDS=()
declare -a FEATURE_FOR_ID=()
if [ -f "$TASKS" ]; then
  while IFS='|' read -r tid feat status; do
    [ "$status" = "IN_PROGRESS" ] && IN_PROGRESS_IDS+=("$tid")
    FEATURE_FOR_ID[$tid]="$feat"
  done < <(python3 - "$TASKS" <<'PYEOF'
import sys, re, pathlib
text = pathlib.Path(sys.argv[1]).read_text()
cur = {}
for raw in text.splitlines():
    line = raw.rstrip()
    if not line.strip() or line.lstrip().startswith('#'): continue
    if re.match(r'^- id:', line):
        if cur: print(f"{cur['id']}|{cur.get('feature','')}|{cur.get('status','PROPOSED')}"); cur={}
        cur['id'] = line.split(':',1)[1].strip()
        continue
    m = re.match(r'^\s{2,4}(\w+):\s*(.+)', line)
    if m and cur: cur[m.group(1)] = m.group(2).strip().strip('"')
if cur: print(f"{cur['id']}|{cur.get('feature','')}|{cur.get('status','PROPOSED')}")
PYEOF
)
fi

if [ "$SHOW_MISSING" = 1 ]; then
  echo "Tasks with status=IN_PROGRESS but no handoff yet:"
  echo ""
  for tid in "${IN_PROGRESS_IDS[@]}"; do
    h="$HANDOFF/${FEATURE_FOR_ID[$tid]:-UNKNOWN}/$tid.md"
    if [ ! -f "$h" ]; then
      echo "  ⚠ $tid  (expected: $h)"
    fi
  done
  echo ""
  exit 0
fi

# walk all handoffs
count=0
while IFS= read -r -d '' f; do
  if [ -n "$FILTER" ] && ! echo "$f" | grep -q "/$FILTER/"; then continue; fi
  rel="${f#$ROOT/}"
  size=$(wc -c < "$f" | tr -d ' ')
  mtime=$(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$f" 2>/dev/null || stat -c '%y' "$f" 2>/dev/null | cut -d. -f1)
  # extract ## Status field if present
  status_field=$(awk '/^## Status:/{flag=1; next} /^## /{flag=0} flag && NF{print; exit}' "$f" 2>/dev/null | sed 's/^ *//;s/ *$//' | head -c 40)
  [ -z "$status_field" ] && status_field="(no Status field)"
  printf "  %-50s  %5s bytes  %s  %s\n" "$rel" "$size" "$mtime" "$status_field"
  count=$((count+1))
done < <(find "$HANDOFF" -name '*.md' -type f -print0 2>/dev/null | sort -z)

echo ""
echo "Total: $count handoff file(s)"
