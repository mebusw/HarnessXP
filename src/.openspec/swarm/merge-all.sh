#!/usr/bin/env bash
# .openspec/swarm/merge-all.sh
#
# Walk through tasks in release_order. For each business repo:
#   1. Group tasks by app_repo
#   2. For each REVIEWED task: rebase the feature branch on origin/<default>
#   3. Merge --no-ff into the default branch
#   4. Verify with `git merge-base --is-ancestor` (PHANTOM MERGE GUARD)
#   5. If script_options.build_check=1, run the test command and roll back on failure
#   6. Clean up the worktree and the feature branch
#   7. Append "--- Merged at: <sha> ---" to the handoff file
#   8. Update registry/tasks.yaml: status → MERGED + last_verification
#
# Environment knobs (override per-run):
#   BUILD_CHECK=1           # run test_command after each merge, roll back on failure
#   RELEASE_GATE=1          # pause after each release_blocker repo for human confirmation
#   AGENT_TIMEOUT=1800      # (used by launch-agents.sh, not here)
#   SKIP_PHANTOM_GUARD=1    # NOT RECOMMENDED. Skip the ancestor check.
#
# Config: reads harnessspec.yml at the orchestrator root.
# Dependencies: bash 3.2 (macOS default), git, python3.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ORCH_ROOT="$ROOT"
TASKS="$ROOT/.openspec/registry/tasks.yaml"
CONFIG="$ROOT/harnessspec.yml"
REVIEWS="$ROOT/.openspec/reviews"
HANDOFF="$ROOT/.openspec/handoff"

if [ ! -f "$TASKS" ]; then
  echo "✗ missing $TASKS" >&2
  exit 1
fi
if [ ! -f "$CONFIG" ]; then
  echo "✗ missing $CONFIG (run bin/init or bin/install first)" >&2
  exit 1
fi

# ----- knobs -----
BUILD_CHECK="${BUILD_CHECK:-}"
RELEASE_GATE="${RELEASE_GATE:-}"
SKIP_PHANTOM_GUARD="${SKIP_PHANTOM_GUARD:-}"

# ----- parse config once into bash variables (via tmpfile for bash 3.2) -----
TMP_CONFIG="$(mktemp -t merge-all-cfg.XXXXXX.tsv)"
trap 'rm -f "${TMP_CONFIG:-}" "${TMP_SORTED:-}"' EXIT

python3 - "$CONFIG" "$TMP_CONFIG" <<'PYEOF'
import sys, yaml, json
cfg_path, out = sys.argv[1], sys.argv[2]
cfg = yaml.safe_load(open(cfg_path))
repos = {r['name']: r for r in cfg.get('repos', [])}
release_order = cfg.get('release_order', list(repos.keys()) + ['orchestrator'])
script_options = cfg.get('script_options', {}) or {}
build_check = '' if script_options.get('build_check', 0) else ''
release_gate = '' if script_options.get('release_gate', 0) else ''
with open(out, 'w') as f:
    # header line
    f.write(f"# release_order\tbuild_check\trelease_gate\n")
    f.write(f"{'|'.join(release_order)}\t{script_options.get('build_check', '')}\t{script_options.get('release_gate', '')}\n")
    # repo info
    for name, r in repos.items():
        f.write(f"REPO\t{name}\t{r.get('path','')}\t{r.get('default_branch','')}\t{r.get('test_command','')}\t{int(bool(r.get('release_blocker', False)))}\n")
PYEOF

# Read header + first data line for global knobs
HEADER="$(head -1 "$TMP_CONFIG")"
GLOBALS="$(sed -n '2p' "$TMP_CONFIG")"
RELEASE_ORDER_STR="$(echo "$GLOBALS" | cut -f1)"
CFG_BUILD_CHECK="$(echo "$GLOBALS" | cut -f2)"
CFG_RELEASE_GATE="$(echo "$GLOBALS" | cut -f3)"
BUILD_CHECK="${BUILD_CHECK:-$CFG_BUILD_CHECK}"
RELEASE_GATE="${RELEASE_GATE:-$CFG_RELEASE_GATE}"

# build bash array from pipe-delimited string
IFS='|' read -r -a RELEASE_ORDER <<< "$RELEASE_ORDER_STR"

# repo map written by python as a tmpfile (bash 3.2 has no assoc arrays)
TMP_REPOS="$(mktemp -t merge-all-repos.XXXXXX.tsv)"
trap 'rm -f "${TMP_CONFIG:-}" "${TMP_SORTED:-}" "${TMP_REPOS:-}"' EXIT
grep '^REPO\t' "$TMP_CONFIG" > "$TMP_REPOS" || true

repo_path() {
  local name="$1"
  awk -F'\t' -v n="$name" '$1=="REPO" && $2==n {print $3; exit}' "$TMP_REPOS"
}
repo_default_branch() {
  local name="$1"
  awk -F'\t' -v n="$name" '$1=="REPO" && $2==n {print $4; exit}' "$TMP_REPOS"
}
repo_test_command() {
  local name="$1"
  awk -F'\t' -v n="$name" '$1=="REPO" && $2==n {print $5; exit}' "$TMP_REPOS"
}
repo_is_blocker() {
  local name="$1"
  awk -F'\t' -v n="$name" '$1=="REPO" && $2==n {print $6; exit}' "$TMP_REPOS"
}

# ----- topologically sort tasks (with the macOS bash 3.2 workaround) -----
SORTED=()
TMP_SORTED="$(mktemp -t merge-all-sorted.XXXXXX.tsv)"
trap 'rm -f "${TMP_CONFIG:-}" "${TMP_SORTED:-}" "${TMP_REPOS:-}"' EXIT

python3 - "$TASKS" "$TMP_SORTED" <<'PYEOF'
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
    m = re.match(r'^\s{2,4}(\w+):\s*(.+?)(?:\s+#.*)?$', line)
    if m and cur:
        v = m.group(2).strip()
        if m.group(1) == 'depends_on':
            v = [x.strip() for x in v.strip('[]').split(',') if x.strip()]
        cur[m.group(1)] = v
if cur: items.append(cur)

graph = {it['id']: set(it.get('depends_on', []) or []) for it in items}
order = []
while graph:
    ready = [k for k, v in graph.items() if not v]
    if not ready:
        print('CYCLE', file=__import__('sys').stderr); break
    ready.sort()
    for k in ready:
        order.append(k); graph.pop(k)
        for s in graph.values(): s.discard(k)

by_id = {it['id']: it for it in items}
for tid in order:
    it = by_id[tid]
    deps = ','.join(it.get('depends_on', []) or [])
    if not deps: deps = '-'
    # pipe-delimited (bash 3.2 + IFS read keeps empty fields)
    print(f"{tid}|{it.get('feature','')}|{it.get('app_repo','')}|{it.get('branch','')}|{it.get('worktree','')}|{deps}|{it.get('status','PROPOSED')}")
PYEOF

while IFS= read -r row || [ -n "$row" ]; do
  SORTED+=("$row")
done < "$TMP_SORTED"

# ----- main loop -----
merged_total=0
skipped_total=0
blocked_total=0
missing_review_total=0
MISSING_REVIEWS=()

for APP_REPO in "${RELEASE_ORDER[@]}"; do
  echo ""
  echo "============================================================"
  echo "▶ app_repo = $APP_REPO"
  echo "============================================================"

  if [ "$APP_REPO" = "orchestrator" ]; then
    REPO_ROOT="$ORCH_ROOT"
  else
    REPO_ROOT="$ORCH_ROOT/$(repo_path "$APP_REPO")"
  fi

  if [ ! -d "$REPO_ROOT/.git" ] && [ ! -f "$REPO_ROOT/.git" ]; then
    echo "  ✗ $REPO_ROOT is not a git repo; skipping" >&2
    continue
  fi

  # default branch: config first, then origin/HEAD, then main/master
  DEFAULT_BRANCH="$(repo_default_branch "$APP_REPO")"
  if [ -z "$DEFAULT_BRANCH" ]; then
    if (cd "$REPO_ROOT" && git symbolic-ref --quiet refs/remotes/origin/HEAD >/dev/null 2>&1); then
      DEFAULT_BRANCH=$(cd "$REPO_ROOT" && git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
    fi
    if [ -z "$DEFAULT_BRANCH" ]; then
      for try_branch in main master; do
        if (cd "$REPO_ROOT" && git show-ref --verify --quiet "refs/remotes/origin/$try_branch"); then
          DEFAULT_BRANCH="$try_branch"
          break
        fi
      done
    fi
  fi
  if [ -z "$DEFAULT_BRANCH" ]; then
    echo "  ✗ cannot determine default branch for $APP_REPO; skipping" >&2
    continue
  fi
  echo "  · $APP_REPO default branch: origin/$DEFAULT_BRANCH"

  # gather tasks for this app_repo
  GROUP=()
  for row in ${SORTED[@]+"${SORTED[@]}"}; do
    IFS='|' read -r TID FEAT AR BR WT DEPS STATUS <<< "$row"
    [ "$DEPS" = "-" ] && DEPS=""
    [ "$AR" = "$APP_REPO" ] && GROUP+=("$row")
  done

  if [ ${#GROUP[@]} -eq 0 ]; then
    echo "  · no tasks for $APP_REPO this round"
    continue
  fi

  merged=0; skipped=0; blocked=0

  for row in "${GROUP[@]}"; do
    IFS='|' read -r TID FEAT AR BR WT DEPS STATUS <<< "$row"
    REVIEW="$REVIEWS/$FEAT/$TID.md"

    # already MERGED → skip
    if [ "${STATUS:-PROPOSED}" = "MERGED" ]; then
      echo "  ↷ $TID: status=MERGED, skipping"
      skipped=$((skipped+1)); continue
    fi
    # not yet REVIEWED → skip
    if [ "${STATUS:-PROPOSED}" != "REVIEWED" ]; then
      echo "  ↷ $TID: status=${STATUS:-?}, not yet REVIEWED, skipping"
      skipped=$((skipped+1)); continue
    fi

    # missing review file → hard error
    if [ ! -f "$REVIEW" ]; then
      echo "  ⚠ $TID: status=REVIEWED but no review file ($REVIEW)" >&2
      MISSING_REVIEWS+=("$TID ($FEAT, expected: $REVIEW)")
      missing_review_total=$((missing_review_total+1))
      skipped=$((skipped+1)); continue
    fi

    # APPROVED verdict (compatible with 9 historical formats)
    DECISION_APPROVED="N"
    if awk '
      BEGIN{IGNORECASE=1; flag=0; found=0}
      /^## ([0-9]+\.[[:space:]]*)?(Decision|决策|Verdict|Final[[:space:]]+Verdict)[[:space:]]*$/{flag=1; next}
      /^## /{flag=0}
      flag && /\*\*APPROVED\*\*/{found=1; exit}
      END{exit !found}
    ' "$REVIEW"; then
      DECISION_APPROVED="Y"
    elif awk '
      BEGIN{IGNORECASE=1; flag=0; found=0}
      /^## ([0-9]+\.[[:space:]]*)?(Decision|决策|Verdict|Final[[:space:]]+Verdict)[[:space:]]*$/{flag=1; next_line=1; next}
      next_line && /^[[:space:]]*$/{next_line=1; next}
      next_line{ if (/^[[:space:]]*APPROVED[[:space:]]*$/ || /^[[:space:]]*\*\*APPROVED\*\*[[:space:]]*$/) {found=1; exit} else {exit} }
      END{exit !found}
    ' "$REVIEW"; then
      DECISION_APPROVED="Y"
    elif grep -qiE '^>?\**[[:space:]]*(Final[[:space:]]+)?[Vv]erdict:[[:space:]]*\**APPROVED\**|^\*\*Decision:[[:space:]]*APPROVED' "$REVIEW"; then
      DECISION_APPROVED="Y"
    fi
    if [ "$DECISION_APPROVED" != "Y" ]; then
      echo "  ↷ $TID: review has no APPROVED verdict, skipping"
      skipped=$((skipped+1)); continue
    fi

    # resolve worktree absolute path
    if [[ "$WT" = /* ]]; then
      ABS_WT="$WT"
    else
      ABS_WT="$ORCH_ROOT/$WT"
    fi

    echo ""
    echo "  ▶ rebase $TID ($BR) on origin/$DEFAULT_BRANCH in $REPO_ROOT"
    ( cd "$REPO_ROOT" && git fetch origin "$DEFAULT_BRANCH" ) || true
    if ! ( cd "$ABS_WT" && git fetch origin "$DEFAULT_BRANCH" && git rebase "origin/$DEFAULT_BRANCH" ); then
      echo "    ✗ rebase conflict — human intervention needed, leaving worktree mid-rebase" >&2
      echo "      see .openspec/swarm/merge-conflict.md for decision matrix" >&2
      blocked=$((blocked+1)); continue
    fi
    ( cd "$ABS_WT" && git push --force-with-lease )

    echo "  ▶ merge $BR → $DEFAULT_BRANCH in $APP_REPO"
    if ! ( cd "$REPO_ROOT" && git checkout "$DEFAULT_BRANCH" && git pull --ff-only && \
           git merge --no-ff "$BR" -m "merge($TID): $(head -1 "$REVIEW" | sed 's/^# //')" && \
           git push ); then
      echo "    ✗ merge command failed — check $REPO_ROOT state" >&2
      blocked=$((blocked+1)); continue
    fi

    # PHANTOM MERGE GUARD
    if [ "$SKIP_PHANTOM_GUARD" != "1" ]; then
      BRANCH_TIP=$(cd "$REPO_ROOT" && git rev-parse "$BR")
      if ! (cd "$REPO_ROOT" && git merge-base --is-ancestor "$BRANCH_TIP" "origin/$DEFAULT_BRANCH" 2>/dev/null); then
        echo "    ✗ PHANTOM MERGE DETECTED — branch tip not in origin/$DEFAULT_BRANCH" >&2
        echo "       rolling back..." >&2
        ( cd "$REPO_ROOT" && git reset --hard HEAD~1 && git push --force-with-lease )
        blocked=$((blocked+1)); continue
      fi
      echo "    ✓ phantom-merge guard: branch tip confirmed in origin/$DEFAULT_BRANCH"
    fi

    # optional build check
    if [ "$BUILD_CHECK" = "1" ]; then
      TEST_CMD="$(repo_test_command "$APP_REPO")"
      if [ -n "$TEST_CMD" ]; then
        echo "  ▶ BUILD_CHECK=1: running $TEST_CMD in $REPO_ROOT"
        if ! ( cd "$REPO_ROOT" && sh -c "$TEST_CMD" ) >/dev/null 2>&1; then
          echo "    ✗ $TEST_CMD FAILED — rolling back merge" >&2
          ( cd "$REPO_ROOT" && git reset --hard HEAD~1 && git push --force-with-lease )
          blocked=$((blocked+1)); continue
        fi
        echo "    ✓ $TEST_CMD passed"
      fi
    fi

    # cleanup
    ( cd "$REPO_ROOT" && git worktree remove --force "$ABS_WT" ) || true
    ( cd "$REPO_ROOT" && git branch -d "$BR" ) || true
    [ -L "$ABS_WT/.openspec" ] && rm -f "$ABS_WT/.openspec" 2>/dev/null || true

    # append "Merged at" to handoff
    HAND_FILE="$HANDOFF/$FEAT/$TID.md"
    if [ -f "$HAND_FILE" ]; then
      SHORT=$(cd "$REPO_ROOT" && git rev-parse --short HEAD)
      echo "" >> "$HAND_FILE"
      echo "--- Merged at: $SHORT ($APP_REPO $DEFAULT_BRANCH) ---" >> "$HAND_FILE"
    else
      echo "  · handoff $HAND_FILE not found (merge still succeeded)"
    fi

    # status → MERGED
    python3 -c "
import re, pathlib
p = pathlib.Path('$TASKS')
text = p.read_text()
new = re.sub(
    r'(id:\\s*$TID\\b.*?status:\\s*)\\w+',
    lambda m: m.group(1) + 'MERGED', text, count=1, flags=re.DOTALL)
if new != text: p.write_text(new); print('  · status → MERGED')
"

    # last_verification
    VERIFY_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    VERIFY_METHOD=$([ "$BUILD_CHECK" = "1" ] && echo "ci" || echo "manual")
    python3 -c "
import re, pathlib
p = pathlib.Path('$TASKS')
text = p.read_text()
pattern = r'(id:\\s*$TID\\b.*?status:\\s*MERGED)(?!.*last_verification)'
new = re.sub(
    pattern,
    lambda m: m.group(1) + '\\n  last_verification:\\n    merged_at: \"$VERIFY_TIME\"\\n    method: \"$VERIFY_METHOD\"',
    text, count=1, flags=re.DOTALL)
if new != text: p.write_text(new)
" || true

    merged=$((merged+1))
  done

  echo ""
  echo "  [$APP_REPO] ✓ merged=$merged   ↷ skipped=$skipped   ✗ blocked=$blocked"
  merged_total=$((merged_total + merged))
  skipped_total=$((skipped_total + skipped))
  blocked_total=$((blocked_total + blocked))

  # cross-repo release gate
  if [ "$(repo_is_blocker "$APP_REPO")" = "1" ] && [ $merged -gt 0 ] && [ "$RELEASE_GATE" = "1" ]; then
    echo ""
    echo "  ⏸ $APP_REPO is a release_blocker and $merged tasks landed."
    echo "     Confirm deploy is OK, then re-run to continue downstream."
    echo "     Confirm: curl -fsSL https://your-deploy-healthcheck"
    echo "     Resume:  RELEASE_GATE=0 bash $ORCH_ROOT/.openspec/swarm/merge-all.sh"
    echo ""
    exit 0
  fi
done

echo ""
echo "============================================================"
echo "Summary: ✓ merged=$merged_total   ↷ skipped=$skipped_total   ✗ blocked=$blocked_total"
echo "============================================================"

if [ $missing_review_total -gt 0 ]; then
  echo "" >&2
  echo "⚠⚠⚠  $missing_review_total REVIEWED task(s) missing review file  ⚠⚠⚠" >&2
  for m in "${MISSING_REVIEWS[@]}"; do
    echo "  - $m" >&2
  done
  echo "  Fix: have the reviewer write per-task stubs (1:1 review-per-task)" >&2
fi
