#!/usr/bin/env bash
# bin/sanitize — Scan a HarnessSpec install for business-specific strings
# that should NOT be in the public framework.
#
# Usage:
#   bin/sanitize <dir>           # default: ./orchestrator
#
# What it flags (override with HARNESSSPEC_REDACT):
#   - company names (default list)
#   - internal URLs
#   - API key prefixes
#   - product-specific terminology
#
# Output: a report of suspect lines, with file:line:content.
# Does NOT modify files. Use --apply to auto-comment them.

set -euo pipefail

TARGET="${1:-./orchestrator}"

if [ ! -d "$TARGET" ]; then
  echo "✗ $TARGET is not a directory" >&2
  exit 1
fi

# Default red-flag patterns. Override with HARNESSSPEC_REDACT env var
# (space-separated, grep extended-regex).
DEFAULT_PATTERNS='优普丰|youpuf|yufeng|uperform|2026 优普丰课程平台|api\.example\.com|swarm-orchestrator[^/]'
PATTERNS="${HARNESSSPEC_REDACT:-$DEFAULT_PATTERNS}"

echo ""
echo "▶ Scanning $TARGET for business-specific strings..."
echo "  Patterns: $PATTERNS"
echo ""

# Files to scan: framework files only, not user data
SCAN_DIRS=( ".claude" ".openspec" "CLAUDE.md" "templates" "harnessspec.yml" )
HITS=0
for d in "${SCAN_DIRS[@]}"; do
  full="$TARGET/$d"
  if [ ! -e "$full" ]; then continue; fi
  if [ -d "$full" ]; then
    while IFS= read -r -d '' f; do
      # skip binary and our own bin/sanitize
      if file "$f" 2>/dev/null | grep -qE "binary|image|zip"; then continue; fi
      # grep with line numbers
      matches="$(grep -nE "$PATTERNS" "$f" 2>/dev/null || true)"
      if [ -n "$matches" ]; then
        while IFS= read -r line; do
          ln="$(echo "$line" | cut -d: -f1)"
          content="$(echo "$line" | cut -d: -f2-)"
          echo "  ⚠ $f:$ln  $content"
          HITS=$((HITS+1))
        done <<< "$matches"
      fi
    done < <(find "$full" -type f -print0)
  else
    matches="$(grep -nE "$PATTERNS" "$full" 2>/dev/null || true)"
    if [ -n "$matches" ]; then
      while IFS= read -r line; do
        ln="$(echo "$line" | cut -d: -f1)"
        content="$(echo "$line" | cut -d: -f2-)"
        echo "  ⚠ $full:$ln  $content"
        HITS=$((HITS+1))
      done <<< "$matches"
    fi
  fi
done

echo ""
if [ "$HITS" -eq 0 ]; then
  echo "✓ no suspect strings found"
  exit 0
else
  echo "✗ found $HITS suspect lines"
  echo ""
  echo "  These need to be either:"
  echo "  1. Generalized (e.g. 'mp-app/backend/admin' → 'business repos A/B/C')"
  echo "  2. Moved to a config (e.g. harnessspec.yml)"
  echo "  3. Removed entirely if not load-bearing"
  echo ""
  echo "  Custom patterns: HARNESSSPEC_REDACT='pattern1|pattern2' bin/sanitize"
  exit 1
fi
