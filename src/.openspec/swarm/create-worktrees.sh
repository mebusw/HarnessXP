#!/usr/bin/env bash
# .openspec/swarm/create-worktrees.sh
#
# Read tasks.yaml + HarnessXP.yml, create a worktree per PROPOSED task
# in the appropriate business repo. Symlink .openspec/ into each worktree
# so subagent writes land in the orchestrator.
#
# Usage:
#   bash create-worktrees.sh                    # all PROPOSED tasks
#   bash create-worktrees.sh COURSE_LEARNING    # only tasks starting with COURSE_LEARNING
#   bash create-worktrees.sh --swarm AUTH       # swarm mode: create even if deps not met (launch phase controls)
#
# Config: HarnessXP.yml + .openspec/registry/tasks.yaml
# Dependencies: bash 3.2, git, python3

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ORCH_ROOT="$ROOT"
TASKS="$ROOT/.openspec/registry/tasks.yaml"
CONFIG="$ROOT/HarnessXP.yml"

if [ ! -f "$TASKS" ]; then echo "✗ $TASKS missing" >&2; exit 1; fi
if [ ! -f "$CONFIG" ]; then echo "✗ $CONFIG missing (run bin/install)" >&2; exit 1; fi

FILTER=""
SWARM_MODE=0
if [ "${1:-}" = "--swarm" ]; then SWARM_MODE=1; FILTER="${2:-}"; else FILTER="${1:-}"; fi

# load repo map (pipe-delimited for bash 3.2)
TMP_REPOS="$(mktemp -t cw-repos.XXXXXX.tsv)"
trap 'rm -f "${TMP_REPOS:-}"' EXIT
python3 - "$CONFIG" "$TMP_REPOS" <<'PYEOF'
import sys, yaml
cfg_path, out = sys.argv[1], sys.argv[2]
cfg = yaml.safe_load(open(cfg_path))
with open(out, 'w') as f:
    for r in cfg.get('repos', []):
        f.write(f"{r['name']}|{r.get('path','')}|{r.get('default_branch','')}\n")
PYEOF

repo_path() {
  local name="$1"
  awk -F'|' -v n="$name" '$1==n {print $2; exit}' "$TMP_REPOS"
}
repo_default_branch() {
  local name="$1"
  awk -F'|' -v n="$name" '$1==n {print $3; exit}' "$TMP_REPOS"
}

# parse tasks.yaml → pipe-delimited rows: tid|app_repo|branch|worktree|status|deps|ready
TMP_ROWS="$(mktemp -t cw-rows.XXXXXX.tsv)"
trap 'rm -f "${TMP_REPOS:-}" "${TMP_ROWS:-}"' EXIT
python3 - "$TASKS" "$TMP_ROWS" <<'PYEOF'
import sys, re, pathlib
src, dst = sys.argv[1], sys.argv[2]
text = pathlib.Path(src).read_text()
items = []
cur = {}
for raw in text.splitlines():
    line = raw.rstrip()
    if not line.strip() or line.lstrip().startswith('#'): continue
    if re.match(r'^- id:', line):
        if cur: items.append(cur); cur = {}
        cur['id'] = line.split(':', 1)[1].strip()
        continue
    m = re.match(r'^\s{2,4}(\w+):\s*(.+)$', line)
    if m and cur:
        v = m.group(2).strip().strip('"')
        if m.group(1) == 'depends_on':
            v = [x.strip() for x in v.strip('[]').split(',') if x.strip()]
        cur[m.group(1)] = v
if cur: items.append(cur)
merged_ids = {it['id'] for it in items if it.get('status') == 'MERGED'}
with open(dst, 'w') as f:
    for it in items:
        if not all(k in it for k in ('id', 'app_repo', 'branch', 'worktree')): continue
        status = it.get('status', 'PROPOSED')
        deps = it.get('depends_on', []) or []
        deps_csv = ','.join(deps) if deps else ''
        ready = 'Y' if status == 'PROPOSED' and all(d in merged_ids for d in deps) else 'N'
        f.write(f"{it['id']}|{it['app_repo']}|{it['branch']}|{it['worktree']}|{status}|{deps_csv}|{ready}\n")
PYEOF

ROWS=()
while IFS= read -r row || [ -n "$row" ]; do
  ROWS+=("$row")
done < "$TMP_ROWS"

if [ ${#ROWS[@]} -eq 0 ]; then
  echo "✗ no parseable tasks in $TASKS (need id/app_repo/branch/worktree fields)" >&2
  exit 1
fi

# cache "we already fetched this repo"
REPO_FETCHED=""

for row in "${ROWS[@]}"; do
  IFS='|' read -r TID APP_REPO BRANCH WT_PATH STATUS DEPS READY <<< "$row"
  if [ -n "$FILTER" ] && [[ "$TID" != ${FILTER}* ]]; then continue; fi

  if [ "$READY" != "Y" ]; then
    if [ "$SWARM_MODE" = 1 ] && [ "${STATUS:-PROPOSED}" = "PROPOSED" ]; then
      : # swarm mode: launch controls dependencies by wave
    else
      if [ "${STATUS:-PROPOSED}" != "PROPOSED" ]; then
        echo "  ↷ $TID: status=${STATUS:-?}, skipping"
      else
        echo "  ↷ $TID: deps not MERGED (${DEPS:-none}), skipping"
      fi
      continue
    fi
  fi

  # umbrella reviewer task: no worktree, no branch, runs after all workers
  if [ -z "$BRANCH" ] || [ "$BRANCH" = "null" ] || [ -z "$WT_PATH" ] || [ "$WT_PATH" = "null" ]; then
    echo "  ↷ $TID: umbrella task (no worktree/branch), skipping worktree creation"
    continue
  fi

  # resolve worktree absolute path
  if [[ "$WT_PATH" = /* ]]; then
    ABS_WT="$WT_PATH"
  elif [[ "$WT_PATH" = ..* ]]; then
    ABS_WT="$ORCH_ROOT/$WT_PATH"
  else
    ABS_WT="$ORCH_ROOT/$WT_PATH"
  fi

  # hard rule: worktree must be a subdir, never the repo root
  if [ "$APP_REPO" != "orchestrator" ]; then
    REPO_ROOT="$ORCH_ROOT/$(repo_path "$APP_REPO")"
    if [ "$ABS_WT" = "$REPO_ROOT" ] || [[ "$ABS_WT" = "$REPO_ROOT/"* && ! "$ABS_WT" = *"/wt-"* ]]; then
      echo "  ✗ $TID: worktree path '$WT_PATH' points to repo root or non-wt subdir" >&2
      echo "       must be a wt-<task-id> subdir under $REPO_ROOT" >&2
      exit 5
    fi
  fi

  echo ""
  echo "▶ $TID  app_repo=$APP_REPO  branch=$BRANCH  status=$STATUS → $ABS_WT"

  if [ -d "$ABS_WT" ]; then
    echo "  · worktree already exists, skipping"
    continue
  fi

  # resolve repo root and base branch
  if [ "$APP_REPO" = "orchestrator" ]; then
    REPO_ROOT="$ORCH_ROOT"
    BASE_BRANCH="$(repo_default_branch "$APP_REPO")"
    BASE_BRANCH="${BASE_BRANCH:-main}"
  else
    R_PATH="$(repo_path "$APP_REPO")"
    if [ -z "$R_PATH" ]; then
      echo "  ✗ app_repo '$APP_REPO' not in HarnessXP.yml" >&2
      exit 2
    fi
    REPO_ROOT="$ORCH_ROOT/$R_PATH"
    BASE_BRANCH="$(repo_default_branch "$APP_REPO")"
    BASE_BRANCH="${BASE_BRANCH:-main}"
  fi

  if [ ! -d "$REPO_ROOT/.git" ] && [ ! -f "$REPO_ROOT/.git" ]; then
    echo "  ✗ $REPO_ROOT is not a git repo" >&2
    echo "    hint: cd $REPO_ROOT && git init && git add . && git commit -m 'init'" >&2
    exit 3
  fi

  # fetch once per repo
  case " $REPO_FETCHED " in
    *" $APP_REPO "*) ;;
    *) ( cd "$REPO_ROOT" && git fetch origin "$BASE_BRANCH" 2>/dev/null || true ); REPO_FETCHED="$REPO_FETCHED $APP_REPO" ;;
  esac

  if ! ( cd "$REPO_ROOT" \
        && if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
             git worktree add "$ABS_WT" "$BRANCH"
           else
             git worktree add -b "$BRANCH" "$ABS_WT" "$BASE_BRANCH"
           fi ); then
    echo "  ✗ worktree creation failed for $TID" >&2
    exit 4
  fi

  # symlink .openspec/ for business repos so subagent writes land in orchestrator
  if [ "$APP_REPO" != "orchestrator" ]; then
    ln -s "$ORCH_ROOT/.openspec" "$ABS_WT/.openspec"
    echo "  · symlink: $ABS_WT/.openspec → $ORCH_ROOT/.openspec"
  fi

  echo "  ✓ $TID ready"
done

echo ""
echo "============================================================"
echo "Worktree summary by repo:"
for app in orchestrator $(awk -F'|' '{print $1}' "$TMP_REPOS"); do
  if [ "$app" = "orchestrator" ]; then
    RR="$ORCH_ROOT"
  else
    RP="$(repo_path "$app")"
    RR="$ORCH_ROOT/$RP"
    [ -z "$RP" ] && continue
  fi
  if [ -d "$RR/.git" ] || [ -f "$RR/.git" ]; then
    echo ""
    echo "[$app] ($RR)"
    ( cd "$RR" && git worktree list ) || true
  fi
done
echo ""
echo "✓ create-worktrees complete"
