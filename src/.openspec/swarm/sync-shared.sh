#!/usr/bin/env bash
# .openspec/swarm/sync-shared.sh
#
# Pull orchestrator's .openspec/shared/* into each business repo's
# shared_target (configured in HarnessXP.yml).
#
# Usage:
#   bash sync-shared.sh                       # every repo in config (default)
#   bash sync-shared.sh <repo-name>           # one repo
#   bash sync-shared.sh all                   # every repo in config
#   bash sync-shared.sh --check all           # verify only, don't write
#   bash sync-shared.sh --check <repo-name>   # verify one
#
# The destination path is repos[].shared_target from HarnessXP.yml.
# Typical values: src/shared (Node/RN), lib/shared (Flutter).
#
# Dependencies: bash 3.2, no Python.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ORCH_ROOT="$ROOT"
SHARED_SRC="$ORCH_ROOT/.openspec/shared"
CONFIG="$ORCH_ROOT/HarnessXP.yml"

if [ ! -d "$SHARED_SRC" ]; then
  echo "✗ no shared contracts at $SHARED_SRC" >&2
  echo "  Drop openapi.yaml / types.ts / config.schema.json into .openspec/shared/" >&2
  exit 1
fi
if [ ! -f "$CONFIG" ]; then
  echo "✗ $CONFIG missing" >&2
  exit 1
fi

CHECK_ONLY=0
if [ "${1:-}" = "--check" ]; then
  CHECK_ONLY=1
  shift
fi

TARGETS=("$@")
if [ ${#TARGETS[@]} -eq 0 ]; then
  # Default: sync every repo, like `sync-shared.sh all`.
  TARGETS=("all")
fi

# load repo map
TMP_REPOS="$(mktemp -t sync-shared.XXXXXX.tsv)"
trap 'rm -f "${TMP_REPOS:-}"' EXIT
python3 - "$CONFIG" "$TMP_REPOS" <<'PYEOF'
import sys, yaml
cfg_path, out = sys.argv[1], sys.argv[2]
cfg = yaml.safe_load(open(cfg_path))
with open(out, 'w') as f:
    for r in cfg.get('repos', []):
        f.write(f"{r['name']}|{r.get('path','')}|{r.get('shared_target','')}\n")
PYEOF

repo_path() {
  local name="$1"
  awk -F'|' -v n="$name" '$1==n {print $2; exit}' "$TMP_REPOS"
}
repo_shared_target() {
  local name="$1"
  awk -F'|' -v n="$name" '$1==n {print $3; exit}' "$TMP_REPOS"
}

if [ "${TARGETS[0]}" = "all" ]; then
  TARGETS=( $(awk -F'|' '{print $1}' "$TMP_REPOS") )
fi

# which contracts to sync
CONTRACTS=(openapi.yaml types.ts config.schema.json)
if [ -f "$CONFIG" ]; then
  CONTRACTS=( $(python3 -c "import yaml; print(' '.join(yaml.safe_load(open('$CONFIG')).get('shared_contracts', []) or ['openapi.yaml','types.ts','config.schema.json']))") )
fi

sync_one() {
  local target="$1"
  local rpath rtarget
  rpath="$(repo_path "$target")"
  rtarget="$(repo_shared_target "$target")"
  if [ -z "$rpath" ] || [ -z "$rtarget" ]; then
    echo "  ✗ $target: missing path or shared_target in HarnessXP.yml" >&2
    return 1
  fi
  local dst="$ORCH_ROOT/$rpath/$rtarget"
  if [ ! -d "$dst" ]; then
    echo "  ✗ $target: target dir $dst does not exist" >&2
    echo "    hint: mkdir -p $dst and add to .gitignore" >&2
    return 1
  fi

  echo ""
  echo "▶ $target → $dst"
  for f in "${CONTRACTS[@]}"; do
    if [ ! -f "$SHARED_SRC/$f" ]; then
      echo "  · skip $f (not in $SHARED_SRC)"
      continue
    fi
    if [ "$CHECK_ONLY" = 1 ]; then
      if [ ! -f "$dst/$f" ]; then
        echo "  ✗ $f MISSING"
      elif ! diff -q "$SHARED_SRC/$f" "$dst/$f" >/dev/null 2>&1; then
        echo "  ⚠ $f DRIFT (orchestrator ≠ local)"
      else
        echo "  ✓ $f in sync"
      fi
    else
      if [ -f "$dst/$f" ] && ! diff -q "$SHARED_SRC/$f" "$dst/$f" >/dev/null 2>&1; then
        echo "  ⚠ $f will overwrite (drift detected)"
      fi
      cp "$SHARED_SRC/$f" "$dst/$f"
      echo "  ✓ $f written"
    fi
  done
}

for t in "${TARGETS[@]}"; do
  sync_one "$t"
done

echo ""
if [ "$CHECK_ONLY" = 1 ]; then
  echo "✓ check complete"
else
  echo "✓ sync complete. Reminder: business repos must commit + push the updated shared/*."
fi
