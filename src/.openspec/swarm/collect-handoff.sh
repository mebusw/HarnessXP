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

# parse registry for cross-reference (plain TSV; bash 3.2 has no assoc arrays)
TMP_MAP="$(mktemp -t collect-handoff.XXXXXX.tsv)"
trap 'rm -f "${TMP_MAP:-}"' EXIT
if [ -f "$TASKS" ]; then
  python3 - "$TASKS" > "$TMP_MAP" <<'PYEOF'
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
fi

if [ "$SHOW_MISSING" = 1 ]; then
  echo "Tasks with status=IN_PROGRESS but no handoff yet:"
  echo ""
  while IFS='|' read -r tid feat status; do
    [ -z "${tid:-}" ] && continue
    [ "$status" = "IN_PROGRESS" ] || continue
    h="$HANDOFF/${feat:-UNKNOWN}/$tid.md"
    if [ ! -f "$h" ]; then
      echo "  ⚠ $tid  (expected: $h)"
    fi
  done < "$TMP_MAP"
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
  # extract ## Status field (inline value, or first non-empty body line)
  status_field=$(awk '
    /^## Status:/{
      v=$0; sub(/^## Status:[[:space:]]*/, "", v)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (v != "") { print v; exit }
      flag=1; next
    }
    /^## /{ flag=0 }
    flag && NF { gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit }
  ' "$f" 2>/dev/null | head -c 40)
  [ -z "$status_field" ] && status_field="(no Status field)"
  printf "  %-50s  %5s bytes  %s  %s\n" "$rel" "$size" "$mtime" "$status_field"
  count=$((count+1))
done < <(find "$HANDOFF" -name '*.md' -type f -print0 2>/dev/null | sort -z)

echo ""
echo "Total: $count handoff file(s)"
