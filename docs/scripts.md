# Scripts reference

> The 6 shell scripts in `.openspec/swarm/` plus the decision
> matrix. These are the only scripts HarnessSpec ships with —
> everything else is convention enforced by the agents.

---

## The contract

All scripts:
- Use `set -euo pipefail`
- Read `harnessspec.yml` for repo + config
- Write status changes to `.openspec/registry/tasks.yaml`
  (atomically: read, mutate, write, no in-place edit)
- Log to stdout; the master controller captures the log
- Return non-zero on any failure that should halt the pipeline

The scripts never:
- Edit code in any business repo
- Edit `shared/` (that's the architect's job)
- Push to a default branch without the `merge-all.sh` rebase +
  phantom-merge guard dance
- Run `git push --force` (only `--force-with-lease` is allowed,
  in `merge-all.sh` only)

---

## 1. `create-worktrees.sh`

**Purpose**: Create a `wt-<task-id>/` worktree in the right
business repo for every PROPOSED task.

**Usage**:
```bash
bash .openspec/swarm/create-worktrees.sh [<FEATURE>]
# <FEATURE> optional; if omitted, all PROPOSED tasks
```

**What it does**:
1. Reads `tasks.yaml`, filters to PROPOSED + (optional FEATURE)
2. For each, resolves the target repo from `app_repo` +
   `harnessspec.yml`
3. Verifies the worktree path is **never the repo root** (P1-3
   rule)
4. Runs `git worktree add` for the feature branch
5. For business repos, creates a `.openspec` symlink in the
   worktree pointing back to the orchestrator (so the worker's
   handoff lands in the right place)

**Failure modes**:
- Worktree path would be the repo root → halt, log the
  violation
- The target repo is not a git repo → halt
- A worktree with the same name already exists → halt (you
  probably want `sweep-worktrees.sh` first)

---

## 2. `sync-shared.sh`

**Purpose**: Pull `.openspec/shared/` from the orchestrator into
each business repo.

**Usage**:
```bash
bash .openspec/swarm/sync-shared.sh all
bash .openspec/swarm/sync-shared.sh <repo-name>
bash .openspec/swarm/sync-shared.sh --check
```

**Modes**:
- `all` (default) — sync to every repo in `harnessspec.yml`
- `<repo-name>` — sync to one repo
- `--check` — show diff without writing (CI-friendly)

**What it does**:
- For each target repo, either:
  - Creates a `shared/` symlink pointing at the orchestrator's
    `.openspec/shared/`, OR
  - Copies the files (if the repo is on a different machine)
- Honors each repo's `shared_target` from `harnessspec.yml`

**Failure modes**:
- `shared_target` is outside the repo dir → halt
- The orchestrator's `shared/` is empty → log a warning, exit 0
  (it's not an error, just a fresh setup)

---

## 3. `launch-agents.sh`

**Purpose**: Dispatch subagents for every PROPOSED task,
validate the handoff, roll back on timeout.

**Usage**:
```bash
bash .openspec/swarm/launch-agents.sh [<FEATURE>]
bash .openspec/swarm/launch-agents.sh --parallel <FEATURE>
```

**Knobs** (env vars):
- `AGENT_TIMEOUT` — seconds to wait for handoff (default 1800;
  config in `harnessspec.yml` overrides)
- `POST_LAUNCH_VALIDATE` — 1/0; default 1. Set to 0 to skip
  handoff polling (you'll poll yourself).

**Modes**:
- **serial** (default): one task at a time. Predictable, but
  slow if you have 10+ tasks.
- **parallel** (`--parallel`): one tmux window per agent. Fast,
  but harder to debug.

**What it does**:
1. Reads `tasks.yaml`, filters to PROPOSED + (optional FEATURE)
2. For each, checks `depends_on` — all deps must be MERGED
3. Cross-checks: `worktree` is inside the right `app_repo`'s
   dir; `task_file` exists
4. Flips status → IN_PROGRESS
5. Reads the system prompt from `.claude/agents/<owner>.md`
6. Dispatches the subagent with the right env vars
   (`APP_REPO`, `WORKTREE_BASE`, `ORCHESTRATOR_ROOT`,
   `HANDOFF_DIR`, `REVIEW_DIR`, `SHARED_DIR`)
7. Polls for the handoff file
8. On timeout: rolls status back to PROPOSED, logs a warning

**Failure modes**:
- The worktree doesn't exist → halt
- The owner has no system prompt → halt
- The task file isn't in the orchestrator or the worktree →
  halt
- The worker's worktree is not under the declared `app_repo`'s
  dir → halt (cross-repo write boundary violation)

---

## 4. `merge-all.sh`

**Purpose**: Merge every APPROVED task in `release_order`. The
**only** script that flips REVIEWED → MERGED.

**Usage**:
```bash
bash .openspec/swarm/merge-all.sh <FEATURE>
RELEASE_GATE=0 bash .openspec/swarm/merge-all.sh <FEATURE>
```

**Knobs**:
- `RELEASE_GATE` — 0/1; default 1. Halts after every
  `release_gate: true` repo.

**What it does**, for each APPROVED task in `release_order`:
1. Resolve the target repo
2. `cd` into the repo, fetch origin
3. `git rebase origin/<default>` onto the feature branch
4. **If rebase conflicts**: HALT. See `merge-conflict.md`. The
   worktree is intentionally left mid-rebase.
5. `git merge --no-ff` into default
6. **Phantom-merge guard**:
   `git merge-base --is-ancestor <feature-sha> <default-sha>`
7. If false: roll back the merge (`git reset --hard
   origin/<default>`), halt with a loud error
8. Optional: run the repo's `build_check` command
9. Cleanup the worktree
10. Append `--- Merged at: <sha> ---` to the handoff file
11. Update `tasks.yaml`: REVIEWED → MERGED, add
    `last_verification`

**Failure modes**:
- Rebase conflict → halt (not auto-resolved; not auto-aborted)
- Phantom-merge guard failure → rollback + halt
- Build check failure → halt, status stays REVIEWED
- `RELEASE_GATE=1` and the user types anything other than
  `continue` → halt
- The task's branch is already merged → skip (idempotent)

---

## 5. `collect-handoff.sh`

**Purpose**: Read-only inventory of handoffs. The human's "what
is the swarm doing?" query.

**Usage**:
```bash
bash .openspec/swarm/collect-handoff.sh                  # all
bash .openspec/swarm/collect-handoff.sh <FEATURE>        # one
bash .openspec/swarm/collect-handoff.sh --missing        # stuck
```

**What it does**:
- Walks `.openspec/handoff/`
- For each handoff, prints: relative path, size, mtime, and the
  `## Status:` field's value (first 40 chars)
- With `--missing`: lists every IN_PROGRESS task whose handoff
  is not yet on disk

This is the script you run when you come back from lunch and
want to know "did anything finish while I was gone?"

---

## 6. `sweep-worktrees.sh`

**Purpose**: Remove worktrees that are no longer needed.
**Refuses** to delete worktrees with unmerged unique commits.

**Usage**:
```bash
bash .openspec/swarm/sweep-worktrees.sh                 # interactive
bash .openspec/swarm/sweep-worktrees.sh --dry-run       # report only
bash .openspec/swarm/sweep-worktrees.sh --yes           # skip confirm
```

**What it does**:
1. For each repo in `harnessspec.yml`, list worktrees
2. For each worktree:
   - If `git rev-list --count <default>..<branch>` returns 0
     (fully merged) → offer to remove (with `git worktree
     remove --force` and `git branch -d`)
   - If unique commits exist → ALERT and leave alone
   - If detached → prune
3. Always runs `git worktree prune` to clean up stale records

**Why no `-D`**: production rule. If a worktree has 1 unique
commit, it's the user's work; we never force-delete. Cherry-pick
or merge first, then sweep.

---

## 7. `merge-conflict.md` (not a script)

A **decision matrix** for rebase conflicts. Read it when
`merge-all.sh` halts with "rebase conflict, leaving worktree
mid-rebase". The worktree is intentionally **not cleaned up** so
you (or the next session) can resolve it.

Classifications:
- **3.1** Different parent changed the same field → take theirs
  for trivial, yours for logic
- **3.2** Shared contract field → STOP, route to architect
- **3.3** File deleted → take theirs if intentional
- **3.4** New file you depend on → take theirs
- **3.5** Bot noise (Dependabot) → take theirs, re-apply yours

**Always halt, never auto-resolve**. The script's only valid
responses to a conflict are halt or rollback.

---

## Shell compatibility

All scripts:
- Use `bash 3.2` syntax (no `declare -A`, no `mapfile`, no
  `[[ -v ]]`)
- Use `python3` (not `python`) for YAML parsing
- Use `mktemp` + tmpfiles instead of process substitution +
  heredoc
- Quote every variable (`"$VAR"`, not `$VAR`)

This is to keep them working on macOS, which still ships bash
3.2. The CI runs the scripts on Linux bash 5, but the dev
machines are macs.

---

## Debugging the scripts

```bash
# Trace a single script
bash -x .openspec/swarm/launch-agents.sh USER_AUTH

# Dry-run sweep-worktrees
bash .openspec/swarm/sweep-worktrees.sh --dry-run

# Check shared sync
bash .openspec/swarm/sync-shared.sh --check

# Lint the config
bash bin/lint
```

If a script fails and you can't tell why, the trace mode
(`bash -x`) is the first thing to try. Every command is logged
with its expanded form.
