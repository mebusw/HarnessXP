#!/usr/bin/env bash
# .openspec/swarm/launch-agents.sh
#
# For every PROPOSED task, dispatch a subagent:
#   1. Resolve the worktree (must already exist; run create-worktrees.sh first)
#   2. Resolve the system prompt from .claude/agents/<owner>.md
#   3. Inject APP_REPO / WORKTREE_BASE / ORCHESTRATOR_ROOT / HANDOFF_DIR / etc.
#   4. Launch claude with the prompt (or enqueue in tmux for parallel mode)
#   5. Promote status: PROPOSED → IN_PROGRESS
#   6. Validate: wait up to AGENT_TIMEOUT for handoff to be written; on timeout
#      roll status back to PROPOSED so the next run can retry.
#
# Usage:
#   bash launch-agents.sh                       # all PROPOSED, ready
#   bash launch-agents.sh COURSE_LEARNING       # only matching tasks
#   bash launch-agents.sh --parallel AUTH       # tmux, one window per agent
#
# Config: harnessspec.yml + .openspec/registry/{tasks,agents}.yaml
# Dependencies: bash 3.2, git, python3, claude (Claude Code), tmux (parallel only)

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ORCH_ROOT="$ROOT"
TASKS="$ROOT/.openspec/registry/tasks.yaml"
AGENTS="$ROOT/.openspec/registry/agents.yaml"
PROMPTS_DIR="$ROOT/.claude/agents"
CONFIG="$ROOT/harnessspec.yml"

AGENT_TIMEOUT="${AGENT_TIMEOUT:-1800}"
POST_LAUNCH_VALIDATE="${POST_LAUNCH_VALIDATE:-1}"
MODE="serial"
FILTER=""

if [ "${1:-}" = "--parallel" ]; then MODE="parallel"; FILTER="${2:-}"; shift 2 || true; fi
FILTER="${1:-${FILTER:-}}"

if [ ! -f "$TASKS" ]; then echo "✗ $TASKS missing" >&2; exit 1; fi
if [ ! -f "$CONFIG" ]; then echo "✗ $CONFIG missing" >&2; exit 1; fi

# load global knobs
TIMEOUT_CFG=$(python3 -c "import yaml; print(yaml.safe_load(open('$CONFIG')).get('script_options',{}).get('agent_timeout', 1800))")
AGENT_TIMEOUT="${AGENT_TIMEOUT:-$TIMEOUT_CFG}"

# parse tasks.yaml → pipe-delimited TSV (bash 3.2 keeps empty fields)
TMP_TSV="$(mktemp -t launch-agents.XXXXXX.tsv)"
trap 'rm -f "${TMP_TSV:-}"' EXIT
python3 - "$TASKS" "$TMP_TSV" <<'PYEOF'
import sys, re, pathlib
src, dst = sys.argv[1], sys.argv[2]
text = pathlib.Path(src).read_text()
items = []; cur = {}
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
        if not all(k in it for k in ('id','owner','app_repo','branch','worktree','task_file')): continue
        status = it.get('status', 'PROPOSED')
        deps = it.get('depends_on', []) or []
        deps_csv = ','.join(deps) if deps else ''
        ready = 'Y' if status == 'PROPOSED' and all(d in merged_ids for d in deps) else 'N'
        unmet = ','.join(d for d in deps if d not in merged_ids) if deps else ''
        f.write(f"{it['id']}|{it['owner']}|{it['app_repo']}|{it['branch']}|{it['worktree']}|{it['task_file']}|{status}|{deps_csv}|{ready}|{unmet}\n")
PYEOF

launch_one() {
  local TID="$1" OWNER="$2" APP_REPO="$3" BRANCH="$4" WT_PATH="$5" TASK_FILE="$6"

  # umbrella reviewer task: no worktree, no branch
  if [ -z "$BRANCH" ] || [ "$BRANCH" = "null" ] || [ -z "$WT_PATH" ] || [ "$WT_PATH" = "null" ]; then
    echo "  ⏷ $TID: umbrella task (no worktree/branch); review runs after workers finish"
    return 0
  fi

  # resolve absolute worktree
  local ABS_WT
  if [[ "$WT_PATH" = /* ]]; then ABS_WT="$WT_PATH"
  else ABS_WT="$ORCH_ROOT/$WT_PATH"; fi

  # system prompt
  local PROMPT="$PROMPTS_DIR/$OWNER.md"
  if [ ! -f "$PROMPT" ]; then
    echo "  ✗ $TID: no prompt at $PROMPT" >&2
    return 1
  fi
  if [ ! -d "$ABS_WT" ]; then
    echo "  ✗ $TID: worktree $ABS_WT not found (run create-worktrees.sh first)" >&2
    return 1
  fi

  # cross-check: worktree path must be inside the declared app_repo's dir
  local EXPECTED_REPO_DIR=""
  if [ "$APP_REPO" = "orchestrator" ]; then
    EXPECTED_REPO_DIR="$ORCH_ROOT"
  else
    local R_PATH
    R_PATH=$(python3 -c "import yaml; print((next((r['path'] for r in yaml.safe_load(open('$CONFIG'))['repos'] if r['name']=='$APP_REPO'), '')))")
    if [ -n "$R_PATH" ]; then EXPECTED_REPO_DIR="$ORCH_ROOT/$R_PATH"; fi
  fi
  if [ -n "$EXPECTED_REPO_DIR" ] && ! echo "$ABS_WT" | grep -qF "$EXPECTED_REPO_DIR"; then
    echo "  ✗ $TID: worktree $ABS_WT is not under $EXPECTED_REPO_DIR" >&2
    return 1
  fi

  # task file: prefer orchestrator path, fall back to worktree (with symlink)
  local TASK_FILE_ABS
  if [ -f "$ORCH_ROOT/$TASK_FILE" ]; then TASK_FILE_ABS="$ORCH_ROOT/$TASK_FILE"
  elif [ -f "$ABS_WT/$TASK_FILE" ]; then TASK_FILE_ABS="$ABS_WT/$TASK_FILE"
  else
    echo "  ✗ $TID: task file $TASK_FILE not in orchestrator or worktree" >&2
    return 1
  fi

  echo ""
  echo "▶ $TID  owner=$OWNER  app_repo=$APP_REPO"
  echo "  worktree : $ABS_WT"
  echo "  task file: $TASK_FILE_ABS"

  # PROPOSED → IN_PROGRESS
  python3 -c "
import re, pathlib
p = pathlib.Path('$TASKS')
text = p.read_text()
new = re.sub(
    r'(id:\\s*$TID\\b.*?status:\\s*)\\w+',
    lambda m: m.group(1) + 'IN_PROGRESS', text, count=1, flags=re.DOTALL)
if new != text: p.write_text(new); print('  · status → IN_PROGRESS')
"

  local USER_MSG
  USER_MSG=$(printf '%s\n' \
    "You are working in worktree: $ABS_WT" \
    "Your code repo: $APP_REPO" \
    "Your task file: $TASK_FILE_ABS" \
    "Your system role: $PROMPT" \
    "" \
    "Environment (already injected):" \
    "  APP_REPO=$APP_REPO" \
    "  WORKTREE_BASE=$ABS_WT" \
    "  ORCHESTRATOR_ROOT=$ORCH_ROOT" \
    "  HANDOFF_DIR=$ORCH_ROOT/.openspec/handoff" \
    "  REVIEW_DIR=$ORCH_ROOT/.openspec/reviews" \
    "  SHARED_DIR=$ORCH_ROOT/.openspec/shared" \
    "" \
    "Steps:" \
    "  [1] cd $ABS_WT" \
    "  [2] cat \$PROMPT — treat as system behavior constraints" \
    "  [3] Read \$TASK_FILE_ABS — write code strictly within 'Allowed files'" \
    "  [4] Run the test command from the task file's 'How to verify' section" \
    "  [5] Write your handoff to \$HANDOFF_DIR/<FEATURE>/<TASK-ID>.md (absolute path)" \
    "  [6] git add + commit + git push -u origin \$BRANCH (NEVER push to default branch)" \
    "  [7] Exit" \
  )

  validate_handoff() {
    local TID="$1" FEAT="$2"
    local EXPECTED_HANDOFF="$ORCH_ROOT/.openspec/handoff/$FEAT/$TID.md"
    local POLL_INTERVAL=5
    local ELAPSED=0
    if [ "$POST_LAUNCH_VALIDATE" != "1" ]; then return 0; fi
    if [ -f "$EXPECTED_HANDOFF" ]; then echo "  ✓ $TID: handoff present"; return 0; fi
    if [ "$AGENT_TIMEOUT" = "0" ] || [ -z "$AGENT_TIMEOUT" ]; then
      echo "  ⏳ $TID: waiting for handoff ($EXPECTED_HANDOFF) — no timeout"
      return 0
    fi
    echo "  ⏳ $TID: waiting for handoff (max ${AGENT_TIMEOUT}s)..."
    while [ "$ELAPSED" -lt "$AGENT_TIMEOUT" ]; do
      sleep "$POLL_INTERVAL"
      ELAPSED=$((ELAPSED + POLL_INTERVAL))
      if [ -f "$EXPECTED_HANDOFF" ]; then
        echo "  ✓ $TID: handoff written after ${ELAPSED}s"
        return 0
      fi
    done
    echo "  ⚠ $TID: no handoff after ${AGENT_TIMEOUT}s — rolling status back to PROPOSED"
    python3 -c "
import re, pathlib
p = pathlib.Path('$TASKS')
text = p.read_text()
new = re.sub(
    r'(id:\\s*$TID\\b.*?status:\\s*)\\w+',
    lambda m: m.group(1) + 'PROPOSED', text, count=1, flags=re.DOTALL)
if new != text: p.write_text(new)
"
  }

  # derive FEAT from task_file path (.openspec/tasks/<FEAT>/<TID>.md)
  local FEAT
  FEAT=$(echo "$TASK_FILE" | sed -n 's|.*/tasks/\([^/]*\)/.*|\1|p; s|.*/handoff/\([^/]*\)/.*|\1|p')
  [ -z "$FEAT" ] && FEAT="UNKNOWN"

  if [ "$MODE" != "parallel" ]; then
    launch_one "$TID" "$OWNER" "$APP_REPO" "$BRANCH" "$WT_PATH" "$TASK_FILE"
    validate_handoff "$TID" "$FEAT" || true
  else
    if ! command -v tmux >/dev/null; then
      echo "  ⚠ tmux not found, falling back to serial for $TID" >&2
      launch_one "$TID" "$OWNER" "$APP_REPO" "$BRANCH" "$WT_PATH" "$TASK_FILE"
      validate_handoff "$TID" "$FEAT" || true
    else
      # write prompt + msg to files (so paths with spaces survive shell quoting)
      local PROMPT_TMP="/tmp/harnessspec-prompt-$$-$TID.txt"
      local MSG_TMP="/tmp/harnessspec-msg-$$-$TID.txt"
      cp "$PROMPT" "$PROMPT_TMP"
      printf '%s' "$USER_MSG" > "$MSG_TMP"
      tmux new-window -n "$TID" -c "$ABS_WT" \
        "bash -c 'export APP_REPO=\"$APP_REPO\" WORKTREE_BASE=\"$ABS_WT\" ORCHESTRATOR_ROOT=\"$ORCH_ROOT\" HANDOFF_DIR=\"$ORCH_ROOT/.openspec/handoff\" REVIEW_DIR=\"$ORCH_ROOT/.openspec/reviews\" SHARED_DIR=\"$ORCH_ROOT/.openspec/shared\" && claude --dangerously-skip-permissions --append-system-prompt \"\$(cat $PROMPT_TMP)\" \"\$(cat $MSG_TMP)\"; read -p \"done, enter to close...\"; rm -f $PROMPT_TMP $MSG_TMP'"
      echo "  ✓ $TID launched in tmux window"
    fi
  fi
}

while IFS='|' read -r TID OWNER APP_REPO BRANCH WT_PATH TASK_FILE STATUS DEPS READY UNMET; do
  [ -z "${TID:-}" ] && continue
  if [ -n "$FILTER" ] && [[ "$TID" != ${FILTER}* ]]; then continue; fi
  if [ "$READY" != "Y" ]; then
    if [ "${STATUS:-PROPOSED}" != "PROPOSED" ]; then
      echo "  ↷ $TID: status=${STATUS:-?}, skipping"
    else
      echo "  ⛔ $TID: deps not MERGED (${UNMET:-${DEPS:-none}}), skipping"
    fi
    continue
  fi
  launch_one "$TID" "$OWNER" "$APP_REPO" "$BRANCH" "$WT_PATH" "$TASK_FILE" || true
done < "$TMP_TSV"

echo ""
echo "✓ launch-agents done (mode=$MODE filter=${FILTER:-all})"
