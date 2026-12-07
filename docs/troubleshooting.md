# Troubleshooting

> When the swarm goes sideways. Read this when something fails
> and you don't know why.

---

## General approach

1. **Re-run `/status <FEATURE>` first.** The state machine is
   the source of truth; the symptom usually makes sense in
   light of the actual state.
2. **Read the script's stdout.** Every script logs to stdout
   and exits non-zero on failure. The last 20 lines are usually
   enough.
3. **Check the worktree on disk.** The worktree is
   intentionally **not** cleaned up on failure. `cd` into it
   and `git status`.
4. **Don't auto-resolve.** The scripts are designed to halt, not
   guess. If you find yourself typing "I'll just rebase and
   force-push", stop and read [`scripts.md`](scripts.md).

---

## "rebase conflict, leaving worktree mid-rebase"

`merge-all.sh` halted during a rebase. The worktree is on disk,
mid-rebase.

**What to do**:
1. `cd <repo>/wt-<task-id>`
2. `git status` — see the conflicted files
3. Read [`.openspec/swarm/merge-conflict.md`](../src/.openspec/swarm/merge-conflict.md)
4. For each conflict, classify it (different parent, contract
   field, file deleted, etc.) and follow the action
5. `git add <resolved files>`
6. `git rebase --continue`
7. `git push --force-with-lease`
8. Re-run `merge-all.sh <FEATURE>`

**What NOT to do**:
- `git rebase --skip` — the script's "don't auto-resolve" rule
  applies to you too
- `git rebase --abort` — that throws away the worker's
  commits. Resolve, don't abort.
- Edit the script to add an auto-resolve heuristic — the
  script's halt is auditable, an auto-resolve is not

---

## "phantom-merge guard tripped"

`merge-all.sh` detected that `git merge` exited 0 but
`git merge-base --is-ancestor` says the feature commit is not
in default. The merge was rolled back.

**What to do**:
1. Read the script's log. The "guard failed" line tells you
   the feature SHA and the default SHA.
2. In the repo, run:
   ```bash
   git log --oneline -5 origin/<default>
   git log --oneline -5 <feature-branch>
   git merge-base --is-ancestor <feature-sha> origin/<default>
   # and observe the exit code
   ```
3. Common cause: someone force-pushed to default while the
   merge was running. Re-run the merge; the rebase will pick
   up the new default HEAD.
4. Less common: a hook rejected the merge but exited 0. Check
   the repo's `.git/hooks/`.

---

## "no handoff after N seconds"

`launch-agents.sh` waited for the worker's handoff file and
timed out. The status was rolled back to PROPOSED.

**What to do**:
1. Check the worktree: `cd <repo>/wt-<task-id>`
2. `git log` — did the worker commit anything?
3. `git status` — is the worktree dirty? The worker may have
   edited files but not committed.
4. If the worker's tmux window is still open (in `--parallel`
   mode), attach to it and read the agent's last output. The
   worker may be stuck on a question.
5. If the worker died (network, OOM, etc.), the worktree
   state is recoverable. Re-run `launch-agents.sh` — the
   status is back to PROPOSED, so it'll re-dispatch.
6. If the worker wrote a partial handoff, read it. The
   `## Status: BLOCKED_ON_BUG` field tells you why.

**Don't**: kill the worker's tmux window and then run
`sweep-worktrees.sh --yes`. That force-removes the worker's
in-progress work.

---

## "release_order is empty" or "release_order has cycles"

If `release_order` is omitted, `merge-all.sh` falls back to all
repos followed by `orchestrator`. If the task dependency graph has
a cycle, the topological sort stops at the cycle and the affected
tasks are not merged that run.

**What to do**:
1. Open `HarnessXP.yml`
2. The `release_order:` field should list the repo names in
   merge order. Each name must match a `repos[].name` entry.
3. If you have `repos: [A, B, C]` and the order matters,
   specify `release_order: [A, B, C]`. If A and B can merge
   in parallel and C must wait, you can do
   `release_order: [A, C]` and `B` is implicit, or you can
   leave `B` out of the order entirely (then it's
   best-effort).
4. There's no explicit "cycle" — `release_order` is just a
   list. If a task's `depends_on` creates a cycle
   (A depends on B, B depends on A), `launch-agents.sh` will
   refuse. Fix the plan.

---

## "worktree path is the repo root"

`create-worktrees.sh` halted because a task's `worktree` field
is the repo root, not a subdirectory.

**What to do**:
1. Open `.openspec/registry/tasks.yaml`
2. Find the task with the bad worktree
3. Fix the `worktree:` field to be a `wt-<task-id>/`
   subdirectory of the repo path. E.g.
   `worktree: ../backend/wt-user-auth-001` for the
   `backend` repo.
4. Re-run `create-worktrees.sh`

The script enforces this rule (P1-3) because a worktree at the
repo root would shadow the repo's own working tree.

---

## "task file not in orchestrator or worktree"

`launch-agents.sh` can't find the per-task brief at
`<task_file>`.

**What to do**:
1. Check the task's `task_file:` field. It should be a
   relative path like `.openspec/tasks/USER_AUTH/USER_AUTH-001.md`.
2. The script looks in two places:
   - The orchestrator (the worker's `.openspec` is a symlink
     to here, so this usually works)
   - The worktree itself (in case the worker pulled the file
     in via a prior step)
3. If neither exists, the architect didn't write the file. Go
   back to `/plan <FEATURE>` and ensure every task has its
   brief.

---

## "no system prompt at .claude/agents/<owner>.md"

`launch-agents.sh` can't find the agent's system prompt.

**What to do**:
1. The task's `owner:` field references an agent that isn't
   in `.claude/registry/agents.yaml`
2. Either:
   - Add the agent to `agents.yaml` and write a system prompt
     for it (see `.claude/agents/` for the 6 standard ones)
   - Or change the task's `owner:` to one of the standard
     agents
3. Re-run `launch-agents.sh`

---

## "the merge succeeded but the branch tip is gone"

This is the phantom-merge case but you caught it later. The
script's guard caught it during the merge; this is the case
where the guard didn't run (older script version, or you ran
`git merge` manually).

**What to do**:
1. `git log --oneline -10 origin/<default>` — see if the
   feature commit is there
2. If yes, you're fine; the merge did happen
3. If no, the commit is lost. Find the worker's branch
   (still on `origin/feat/...`):
   ```bash
   git fetch origin
   git log --oneline origin/feat/<branch>
   ```
4. Re-merge manually:
   ```bash
   git checkout <default>
   git merge --no-ff origin/feat/<branch>
   git push
   ```
5. Update the handoff with the new SHA. Update
   `tasks.yaml` if needed.

This is exactly the case the phantom-merge guard prevents.
Update your scripts if you haven't recently.

---

## "I have 30 stuck worktrees and the repo is on fire"

Don't panic. Don't `rm -rf` them.

**What to do**:
1. `bash .openspec/swarm/sweep-worktrees.sh --dry-run` — see
   what would be removed
2. For each worktree, check `git rev-list --count
   <default>..<branch>`:
   - 0 → merged, safe to remove
   - >0 → has unmerged work, the script will ALERT
3. For ALERTed worktrees: read the branch log, decide whether
   to merge or discard
4. After manual cleanup, re-run `sweep-worktrees.sh` (without
   `--dry-run`)

The script's "no `-D`" rule is the last line of defense. If
you bypass it with `git branch -D`, you may delete work the
user expected to recover.

---

## "the orchestrator's state is corrupted"

`tasks.yaml` is malformed, or the state is incoherent
(e.g. a task is MERGED but `last_verification` is missing).

**What to do**:
1. `git log -p .openspec/registry/tasks.yaml` — find the last
   good commit
2. `git checkout <last-good-sha> -- .openspec/registry/tasks.yaml`
3. The handoff files and verdict files are still on disk; the
   state can usually be reconstructed
4. Re-run `merge-all.sh` — it's idempotent for MERGED tasks
5. For tasks in inconsistent states (REVIEWED but no verdict
   file), re-invoke the reviewer

The state machine is just a YAML file. `git` is the real
authority. If YAML and git disagree, trust git.

---

## "an agent did something I told it not to"

This is the cross-repo write boundary violation. An agent
edited a file it shouldn't have.

**What to do**:
1. Find the offending commit: `git log --all --diff-filter=M
   -- <forbidden-file>` in the repo
2. `git revert <sha>` to undo the change
3. Update the agent's system prompt to be more explicit about
   the boundary
4. The next time the agent runs, the boundary check in
   `launch-agents.sh` will catch the worktree-not-under-app_repo
   case; the in-worktree case is convention-enforced
5. Consider adding a `bin/lint` check for the violation
   pattern (we have a placeholder for this)

---

## "I want to abandon a feature mid-flight"

There's no `ABANDONED` state. The way to abandon is to delete
the work.

**What to do**:
1. `bash .openspec/swarm/sweep-worktrees.sh --dry-run` — see
   what's there
2. For each worktree, decide: discard (delete) or save (push
   to a long-lived branch)
3. `bash .openspec/swarm/collect-handoff.sh <FEATURE>` —
   archive the handoffs (they're the human record of what was
   done)
4. Remove the FEATURE's tasks from `tasks.yaml`
5. Remove `.openspec/specs/<FEATURE>/`, `.openspec/tasks/<FEATURE>/`,
   `.openspec/handoff/<FEATURE>/`, `.openspec/reviews/<FEATURE>/`
6. Commit the cleanup. Move on.
