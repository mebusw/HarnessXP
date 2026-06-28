#!/usr/bin/env bash
# bin/lint — Validate the HarnessSpec structure of an orchestrator install.
#
# Usage:
#   bin/lint <dir>           # default: ./orchestrator
#
# Checks:
#   1. harnessspec.yml exists and is parseable
#   2. Every repo path in config exists and is a git repo
#   3. Every business repo has a CLAUDE.md
#   4. .openspec/swarm/*.sh are present and executable
#   5. .claude/commands/*.md and .claude/agents/*.md are present
#   6. registry/tasks.yaml has correct status enum
#   7. No fall-through scripts (owner-suffix patterns) in any file
#   8. Default branch detection works for every business repo

set -euo pipefail

TARGET="${1:-./orchestrator}"

if [ ! -d "$TARGET" ]; then
  echo "✗ $TARGET is not a directory" >&2
  exit 1
fi

ERRORS=0
WARNINGS=0
ok()   { echo "  ✓ $*"; }
err()  { echo "  ✗ $*"; ERRORS=$((ERRORS+1)); }
warn() { echo "  ⚠ $*"; WARNINGS=$((WARNINGS+1)); }

echo ""
echo "▶ Linting $TARGET"
echo ""

# 1. harnessspec.yml
if [ ! -f "$TARGET/harnessspec.yml" ]; then
  err "harnessspec.yml not found"
else
  ok "harnessspec.yml present"
  # basic YAML parse via python
  if ! python3 -c "import yaml,sys; yaml.safe_load(open('$TARGET/harnessspec.yml'))" 2>/dev/null; then
    err "harnessspec.yml is not valid YAML"
  else
    ok "harnessspec.yml parses"
  fi
  # check required fields
  python3 - "$TARGET/harnessspec.yml" <<'PYEOF' || true
import sys, yaml
p = sys.argv[1]
cfg = yaml.safe_load(open(p))
required = ['version', 'project', 'orchestrator', 'repos', 'release_order', 'shared_contracts', 'status_machine']
for f in required:
    if f not in cfg:
        print(f"MISSING:{f}")
# Check repos list
for r in cfg.get('repos', []):
    for f in ('name', 'path', 'role', 'kind', 'default_branch', 'test_command', 'shared_target', 'agents'):
        if f not in r:
            print(f"REPO_MISSING:{r.get('name','?')}:{f}")
# Check status enum
sm = cfg.get('status_machine', [])
expected = ['PROPOSED', 'IN_PROGRESS', 'REVIEWED', 'MERGED']
if sm != expected:
    print(f"STATUS_MISMATCH:expected={expected},got={sm}")
PYEOF
fi

# 2. repo paths
if [ -f "$TARGET/harnessspec.yml" ]; then
  for rpath in $(python3 -c "import yaml; cfg=yaml.safe_load(open('$TARGET/harnessspec.yml')); [print(r['path']) for r in cfg.get('repos',[])]"); do
    abs_path="$(cd "$TARGET" && cd "$rpath" 2>/dev/null && pwd || true)"
    if [ -z "$abs_path" ]; then
      err "repo path $rpath (from harnessspec.yml) does not resolve from $TARGET"
      continue
    fi
    if [ ! -d "$abs_path/.git" ]; then
      err "$abs_path is not a git repo (no .git)"
    else
      ok "$rpath is a git repo"
    fi
    if [ ! -f "$abs_path/CLAUDE.md" ]; then
      warn "$rpath/CLAUDE.md missing (run bin/init --force to regenerate)"
    else
      ok "$rpath/CLAUDE.md present"
    fi
  done
fi

# 3. swarm scripts
for s in create-worktrees.sh launch-agents.sh merge-all.sh collect-handoff.sh sync-shared.sh sweep-worktrees.sh; do
  p="$TARGET/.openspec/swarm/$s"
  if [ ! -f "$p" ]; then
    err "missing script: $p"
  elif [ ! -x "$p" ]; then
    err "script not executable: $p (chmod +x)"
  else
    if ! bash -n "$p" 2>/dev/null; then
      err "script has syntax errors: $p"
    else
      ok "$s"
    fi
  fi
done

# 4. agents / commands
for d in agents commands; do
  if [ ! -d "$TARGET/.claude/$d" ]; then
    err ".claude/$d/ missing"
  else
    count=$(find "$TARGET/.claude/$d" -name '*.md' -type f | wc -l | tr -d ' ')
    ok ".claude/$d/ has $count .md files"
  fi
done

# 5. registry status enum check
if [ -f "$TARGET/.openspec/registry/tasks.yaml" ]; then
  if grep -qE "status:[[:space:]]*(DONE|BLOCKED|COMPLETED|FINISHED|IN_REVIEW|CHANGES_REQUESTED)" "$TARGET/.openspec/registry/tasks.yaml" 2>/dev/null; then
    err "registry/tasks.yaml has non-canonical status enum (use PROPOSED/IN_PROGRESS/REVIEWED/MERGED)"
  else
    ok "registry/tasks.yaml uses canonical status enum"
  fi
fi

# 6. owner-suffix anti-pattern (forbidden filenames)
if [ -d "$TARGET/.openspec/handoff" ]; then
  bad=$(find "$TARGET/.openspec/handoff" -type f \( -name "*-arch.md" -o -name "*-api.md" -o -name "*-mp.md" -o -name "*-admin.md" -o -name "*-web.md" -o -name "*-mobile.md" -o -name "*-doc.md" -o -name "*-review.md" -o -name "*-umbrella.md" -o -name "*-stub.md" \) 2>/dev/null)
  if [ -n "$bad" ]; then
    err "owner-suffix filenames found (use <TASK-ID>.md, owner in body):"
    echo "$bad" | while IFS= read -r f; do echo "      $f"; done
  fi
fi
if [ -d "$TARGET/.openspec/reviews" ]; then
  bad=$(find "$TARGET/.openspec/reviews" -type f \( -name "*-review.md" -o -name "*-umbrella.md" -o -name "*-stub.md" \) 2>/dev/null)
  if [ -n "$bad" ]; then
    err "owner-suffix filenames in reviews/:"
    echo "$bad" | while IFS= read -r f; do echo "      $f"; done
  fi
fi

# 7. default branch detection
if [ -f "$TARGET/harnessspec.yml" ]; then
  for entry in $(python3 -c "import yaml; cfg=yaml.safe_load(open('$TARGET/harnessspec.yml')); [print(f\"{r['path']}|{r['default_branch']}\") for r in cfg.get('repos',[])]"); do
    rpath="${entry%|*}"
    expect="${entry#*|}"
    abs_path="$(cd "$TARGET" && cd "$rpath" 2>/dev/null && pwd || true)"
    [ -z "$abs_path" ] && continue
    [ ! -d "$abs_path/.git" ] && continue
    actual=$(cd "$abs_path" && git symbolic-ref --quiet --short HEAD 2>/dev/null || echo "DETACHED")
    if [ "$actual" != "$expect" ] && [ "$actual" != "DETACHED" ]; then
      warn "$rpath default branch is '$actual', config says '$expect'"
    fi
  done
fi

echo ""
echo "============================================================"
if [ "$ERRORS" -eq 0 ] && [ "$WARNINGS" -eq 0 ]; then
  echo "✓ all checks passed"
elif [ "$ERRORS" -eq 0 ]; then
  echo "✓ no errors, $WARNINGS warnings"
else
  echo "✗ $ERRORS errors, $WARNINGS warnings"
fi
echo "============================================================"
echo ""

[ "$ERRORS" -eq 0 ]
