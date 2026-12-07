#!/usr/bin/env bash
# bin/install — Copy the HarnessXP framework into an existing orchestrator dir.
#
# Usage:
#   bin/install --target <dir>          # default: ./orchestrator
#   bin/install --target <dir> --force  # overwrite without asking
#
# This script does NOT touch your business repos. It only writes into the
# orchestrator directory. Use bin/init for the full scaffold (which calls
# this script internally).
#
# Dependencies: bash 3.2+, no Python required.

set -euo pipefail

# ----- args -----
TARGET=""
FORCE=0
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

usage() {
  cat <<'EOF'
Usage: bin/install [--target <dir>] [--force]

Options:
  --target <dir>   Path to the orchestrator directory. Default: ./orchestrator
  --force          Overwrite existing files without prompting
  -h, --help       Show this help

What it does:
  Copies src/.claude/, src/.openspec/, src/CLAUDE.md, src/templates/
  from the HarnessXP repo into <dir>/. Does NOT touch business repos.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "✗ unknown arg: $1" >&2; usage; exit 1 ;;
  esac
done

TARGET="${TARGET:-./orchestrator}"

if [ ! -d "$REPO_ROOT/src" ]; then
  echo "✗ src/ not found at $REPO_ROOT/src" >&2
  echo "  Are you running this from inside the HarnessXP repo?" >&2
  exit 1
fi

if [ ! -d "$TARGET" ]; then
  echo "✗ target dir $TARGET does not exist" >&2
  echo "  Create it first, or use bin/init to scaffold from scratch." >&2
  exit 1
fi

# ----- copy -----
copy_dir() {
  local src="$1" dst="$2"
  if [ ! -d "$src" ]; then return 0; fi
  mkdir -p "$dst"
  # -a preserves attributes; --no-target-directory replaces existing
  if [ "$FORCE" = "1" ]; then
    cp -a "$src"/. "$dst"/
  else
    # only copy if not present, or if --force
    cp -an "$src"/. "$dst"/ 2>/dev/null || {
      echo "  ✗ $dst already has files; re-run with --force to overwrite" >&2
      exit 2
    }
  fi
  echo "  ✓ $src → $dst"
}

echo ""
echo "▶ Installing HarnessXP framework into: $TARGET"
echo ""

copy_dir "$REPO_ROOT/src/.claude" "$TARGET/.claude"
copy_dir "$REPO_ROOT/src/.openspec" "$TARGET/.openspec"
copy_dir "$REPO_ROOT/src/templates" "$TARGET/templates"
copy "$REPO_ROOT/src/CLAUDE.md" "$TARGET/CLAUDE.md" 2>/dev/null || true

# Make scripts executable
if [ -d "$TARGET/.openspec/swarm" ]; then
  chmod +x "$TARGET"/.openspec/swarm/*.sh
  echo "  ✓ chmod +x on .openspec/swarm/*.sh"
fi

# Make sure no business-specific strings leaked (defensive check)
if [ -f "$TARGET/CLAUDE.md" ] && grep -qE "优普丰|youpuf|swarm-orchestrator[^/]" "$TARGET/CLAUDE.md" 2>/dev/null; then
  echo "  ⚠ WARNING: found potential business-specific strings in $TARGET/CLAUDE.md" >&2
  echo "    Run bin/sanitize to clean up." >&2
fi

echo ""
echo "✓ install complete"
echo ""
echo "Next steps:"
echo "  1. Edit $TARGET/HarnessXP.yml with your repo list"
echo "  2. Drop your shared contracts into $TARGET/.openspec/shared/"
echo "  3. Run: bash $TARGET/.openspec/swarm/sync-shared.sh all"
echo ""
