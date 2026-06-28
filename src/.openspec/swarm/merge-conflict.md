# merge-conflict.md — decision matrix for rebase conflicts

> Read this when `merge-all.sh` halts with "rebase conflict, leaving
> worktree mid-rebase". The worktree is intentionally **not cleaned up**
> so you (or the next session) can resolve it.

---

## 1. What's happening

`merge-all.sh` is in the middle of `git rebase origin/<default>` on a
feature branch inside a business repo's worktree. The rebase stopped
because the feature branch's commits no longer apply cleanly on top of
the current `default` branch.

**What you see**:

```
▶ rebase COURSE_LEARNING-008 (feat/course-learning-008-api) on origin/main
    ✗ rebase conflict — human intervention needed, leaving worktree mid-rebase
      see .openspec/swarm/merge-conflict.md for decision matrix
      worktree current state: ../backend/wt-course-learning-008
```

**Where the worktree is**: it's still on disk (that's the point of
"leaving mid-rebase"). You can `cd` into it and inspect.

---

## 2. Diagnose first

```bash
cd <repo>/wt-<task-id>
git status           # which files have conflicts
git diff --name-only --diff-filter=U
```

For each conflicted file, decide **why it conflicted**. The
classification below is the most important part of this document.

---

## 3. Decision matrix

### 3.1 Conflict is a "different parent changed the same field"

This is the most common case. The default branch moved (someone else
merged first), and your commit touched the same field.

**Action**: take theirs for the moved-only field, take yours for the
substantive change. If you're unsure, prefer theirs for trivial
reformatting / import order, and yours for actual logic.

```bash
git checkout --theirs path/to/conflicted.ts
# manually re-apply your logic on top
git add path/to/conflicted.ts
```

### 3.2 Conflict is a contract field (openapi.yaml, types.ts, shared/*)

**STOP.** This is a cross-repo contract field. The orchestrator owns
this. **Do not resolve in the business repo.**

**Action**:
1. `git rebase --abort` in the worktree.
2. Write a note in `<orch>/.openspec/handoff/<FEATURE>/<TASK-ID>.md`
   under `## Risks` describing the conflict.
3. The architect agent (or a human) needs to either:
   - update the shared contract and have everyone re-sync, or
   - decide that the field is no longer shared and remove it from
     `shared/`.
4. Re-run `/plan` for this feature to redistribute the work.

### 3.3 Conflict is "the file I edited is gone"

Default branch deleted or renamed a file your branch modified.

**Action**:
- If the deletion was intentional and your changes are obsolete: take
  theirs, drop your version. `git rm <file>`.
- If the deletion was a mistake: rebase should fail with a clearer
  message. Pause and ask the human.

### 3.4 Conflict is "the file I want doesn't exist yet"

Default branch has a new file your branch depends on. (Common when
default is several commits ahead.)

**Action**: take theirs for the new file, then verify your code still
works against the new shape. Run the test command from the task file.

### 3.5 Conflict is merge marker noise from a bot

Some bots (Dependabot, Renovate) auto-commit. Their commits usually
only touch `package.json` / `yarn.lock` and similar.

**Action**: take theirs, then re-apply your package.json edits if
needed. If your branch added a new dependency, manually add it to the
post-rebase `package.json`.

---

## 4. After resolving

Once all conflicts are resolved and `git status` is clean:

```bash
cd <repo>/wt-<task-id>
git rebase --continue
git push --force-with-lease
# Now re-run merge-all.sh:
cd <orch>
RELEASE_GATE=0 bash .openspec/swarm/merge-all.sh
```

The merge-all.sh re-run will pick up the now-merged task and proceed
through the rest of the release order.

---

## 5. If the resolution is unclear

Don't guess. Write a `## Risks` section in the handoff describing the
conflict, set the task back to PROPOSED, and let the master / human
decide:

```bash
# In the worktree, after git rebase --abort
cd <orch>
# Edit tasks.yaml: set the task's status back to PROPOSED
# (don't do this in the worktree — it's the orchestrator's file)
```

Then re-run `/plan <FEATURE>` to redistribute the work with the
newly-discovered constraints.

---

## 6. Why we don't auto-resolve

Production rule: `merge-all.sh` never runs `git rebase --skip` or
`git rebase --abort` on its own. The script's only valid responses
to a rebase conflict are:
1. **Halt** (this case), so a human or the next session can read the
   diff.
2. **Roll back the merge** (if the merge command itself fails).

This is to keep the script's failure modes auditable. Every halt is
explicit; every rollback is in the log. The state machine stays
debuggable.
