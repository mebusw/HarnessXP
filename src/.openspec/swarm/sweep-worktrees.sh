#!/usr/bin/env bash
# .openspec/swarm/sweep-worktrees.sh
#
# Walk every business repo (per HarnessXP.yml) + the orchestrator.
# For each worktree:
#   1. If the worktree's HEAD is fully merged into the repo's default branch,
#      remove the worktree (with --force) and delete the branch (with -d, NOT -D).
#   2. If the worktree is detached, remove it + prune.
#   3. If the worktree has unmerged unique commits, ALERT and leave it alone.
#      (Never `-D` — unique commits are the user's work; we only flag.)
#
# Usage:
#   bash sweep-worktrees.sh                # interactive confirmation
#   bash sweep-worktrees.sh --dry-run      # report only, no action
#   bash sweep-worktrees.sh --yes          # skip confirmation
#
# Why no `-D`: production rule. If a worktree has 1 unique commit the user
# has not seen yet, it is the user's work. We never force-delete.
# Why `--force` for `worktree remove`: the directory may have uncommitted
# noise from interrupted agents. The branch is the part we protect, not
# the directory contents.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ORCH_ROOT="$ROOT"
CONFIG="$ROOT/HarnessXP.yml"

DRY_RUN=0
ASSUME_YES=0
if [ "${1:-}" = "--dry-run" ]; then DRY_RUN=1; fi
if [ "${1:-}" = "--yes" ] || [ "${2:-}" = "--yes" ]; then ASSUME_YES=1; fi

if [ ! -f "$CONFIG" ]; then echo "✗ $CONFIG missing" >&2; exit 1; fi

# resolve each repo + default branch
TMP="$(mktemp -t sweep.XXXXXX.tsv)"
trap 'rm -f "${TMP:-}"' EXIT
python3 - "$CONFIG" "$TMP" <<'PYEOF'
import sys, yaml
cfg_path, out = sys.argv[1], sys.argv[2]
cfg = yaml.safe_load(open(cfg_path))
with open(out, 'w') as f:
    f.write(f"orchestrator|.|\n")
    for r in cfg.get('repos', []):
        f.write(f"{r['name']}|{r.get('path','')}|{r.get('default_branch','main')}\n")
PYEOF

confirm() {
  if [ "$ASSUME_YES" = 1 ]; then return 0; fi
  read -r -p "  $1 [y/N] " ans
  case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

removed_total=0
alerted_total=0

while IFS='|' read -r name path default; do
  if [ "$name" = "orchestrator" ]; then RR="$ORCH_ROOT"
  else RR="$ORCH_ROOT/$path"; fi
  [ ! -d "$RR/.git" ] && [ ! -f "$RR/.git" ] && continue

  echo ""
  echo "▶ $name ($RR)  default=$default"

  # discover default branch if config is empty
  if [ -z "$default" ]; then
    if (cd "$RR" && git symbolic-ref --quiet refs/remotes/origin/HEAD >/dev/null 2>&1); then
      default=$(cd "$RR" && git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
    else
      for try in main master; do
        if (cd "$RR" && git show-ref --verify --quiet "refs/remotes/origin/$try"); then default="$try"; break; fi
      done
    fi
  fi
  # local-only fallback (no origin configured)
  if [ -z "$default" ]; then
    for try in main master; do
      if (cd "$RR" && git show-ref --verify --quiet "refs/heads/$try"); then default="$try"; break; fi
    done
  fi
  if [ -z "$default" ]; then
    default=$(cd "$RR" && git symbolic-ref --quiet --short HEAD 2>/dev/null || true)
  fi
  if [ -z "$default" ]; then
    echo "  ✗ cannot determine default branch, skipping"
    continue
  fi

  # enumerate worktrees
  RR_REAL="$(cd "$RR" && pwd -P)"
  while IFS= read -r line; do
    wt_path=$(echo "$line" | awk '{print $1}')
    wt_sha=$(echo "$line" | awk '{print $2}')
    wt_branch=$(echo "$line" | awk '{print $3}')
    wt_real="$(cd "$wt_path" 2>/dev/null && pwd -P || echo "$wt_path")"
    [ "$wt_real" = "$RR_REAL" ] && continue  # skip the main checkout

    # how many unique commits on this branch vs default?
    unique=$(cd "$RR" && git rev-list --count "$default".."$wt_branch" 2>/dev/null || echo 0)

    if [ "$unique" -eq 0 ]; then
      # fully merged
      if [ "$DRY_RUN" = 1 ]; then
        echo "  [dry-run] would remove: $wt_path  (branch $wt_branch, merged)"
        removed_total=$((removed_total+1))
      else
        if confirm "remove merged worktree $wt_path (branch $wt_branch)?"; then
          ( cd "$RR" && git worktree remove --force "$wt_path" 2>/dev/null ) || true
          ( cd "$RR" && git branch -d "$wt_branch" 2>/dev/null ) || true
          [ -L "$wt_path/.openspec" ] && rm -f "$wt_path/.openspec" 2>/dev/null || true
          echo "  ✓ removed: $wt_path"
          removed_total=$((removed_total+1))
        else
          echo "  ↷ skipped: $wt_path"
        fi
      fi
    else
      # has unique commits — ALERT only
      echo "  ⚠ $wt_path  branch $wt_branch  has $unique unique commit(s) — left alone"
      alerted_total=$((alerted_total+1))
    fi
  done < <(cd "$RR" && git worktree list --porcelain | awk '
    /^worktree /{path=$2}
    /^HEAD /{sha=$2}
    /^branch /{branch=$2; sub("refs/heads/","",branch); print path" "sha" "branch}
  ')

  # always prune stale worktree records (detached etc.)
  if [ "$DRY_RUN" != 1 ]; then ( cd "$RR" && git worktree prune ) || true; fi

done < "$TMP"

echo ""
echo "============================================================"
echo "Summary: removed=$removed_total   alerted=$alerted_total"
echo "============================================================"
if [ "$alerted_total" -gt 0 ]; then
  echo ""
  echo "Alerted worktrees have unmerged unique commits. Review with: git log <branch>"
  echo "  (do not force-delete with -D; cherry-pick or merge first)"
fi
exit 0
