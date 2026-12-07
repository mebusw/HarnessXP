# Slash commands reference

> All 7 slash commands that ship with HarnessXP. Each one is
> a markdown file under `.claude/commands/`. Edit them to fit
> your team.

---

## `/spec <FEATURE_ID>`

**Architect mode: spec**

Turns a brief into `.openspec/specs/<FEATURE>/spec.md`. Asks
1-3 clarifying questions if the brief is too thin (the 6W).
Output: a testable spec with Goal, Users & scenarios,
Functional requirements, Out of scope, Open questions.

**Refuses if**:
- The brief is "fix bug X" (use `/hotfix` instead)
- The brief is single-repo with no cross-repo coupling (use
  Claude Code native)
- The brief is longer than a paragraph (ask the user to break
  it down)

**Output**: 1-3 page spec, committed to a branch and merged to
default. No worktree task — the spec is a regular git change.

See `.claude/commands/spec.md` for the full prompt.

---

## `/plan <FEATURE_ID>`

**Architect mode: plan**

Reads `spec.md` + `HarnessXP.yml`, produces:
- `plan.md` (rationale + release order)
- `tasks.yaml` entries (one per task)
- `task_file` per task (the worker's brief)

Slicing rules: each task touches one repo, ships as one PR,
"Allowed files" ≤ 8 files. If a slice is too big, split it.

**Refuses if**:
- The spec has 0 functional requirements
- The repos in `HarnessXP.yml` don't cover the spec's surface
- The plan would need >20 tasks (that's a feature, not a sprint)

See `.claude/commands/plan.md`.

---

## `/swarm <FEATURE_ID> [--parallel]`

Orchestration flow. 4 steps:
1. `create-worktrees.sh <FEATURE>` — makes `wt-<task-id>` in
   each repo
2. `sync-shared.sh all` — pulls the latest contracts into each
   business repo
3. `launch-agents.sh [--parallel] <FEATURE>` — dispatches
   worker subagents, polls for handoffs
4. If the plan ends with an umbrella reviewer task
   (`<FEATURE>-<N+1>`, `app_repo: orchestrator`), the master
   controller dispatches the reviewer once all worker handoffs
   exist. `launch-agents.sh` launches only the worker tasks and
   skips the umbrella task (which has no branch/worktree).

**Refuses if**:
- No PROPOSED tasks for this FEATURE
- A task's `app_repo` is not in `HarnessXP.yml`
- Worktrees from a prior run still exist
- A repo is not on its default branch

**Recovery**: `collect-handoff.sh <FEATURE>` shows what's done;
`collect-handoff.sh --missing` shows stuck tasks.

See `.claude/commands/swarm.md`.

---

## `/review <FEATURE_ID> [<TASK-ID>]`

Runs the reviewer agent for one or every task with `status:
IN_PROGRESS` and a `READY_FOR_REVIEW` handoff. Writes a verdict
file at `.openspec/reviews/<FEATURE>/<TASK-ID>.md` and flips the
task status:
- `APPROVED` / `APPROVED_WITH_FOLLOWUPS` → `REVIEWED`
- `REQUEST_CHANGES` → stays `IN_PROGRESS` for rework

The first line `**Verdict**:` is what `merge-all.sh` greps for.
Be exact: `APPROVED`, `REQUEST_CHANGES`, or
`APPROVED_WITH_FOLLOWUPS`. No quotes, no other text.

**Self-review guard**: the reviewer MUST NOT be the same agent
that wrote the task. The launch contract records the owner in
the handoff metadata; the reviewer refuses if `owner: reviewer`.

See `.claude/commands/review.md`.

---

## `/merge <FEATURE_ID> [--no-gate]`

The most load-bearing command. For every APPROVED task, in
`release_order`:
1. Rebase feature branch onto current default
2. Merge `--no-ff`
3. **Phantom-merge guard**: `git merge-base --is-ancestor`
4. Optional build_check per repo
5. Cleanup worktree
6. Annotate handoff with `--- Merged at: <sha> ---`
7. Update `tasks.yaml`: REVIEWED → MERGED

`RELEASE_GATE=1` halts after each `release_blocker: true` repo;
the default is `0` (see `script_options.release_gate`). `--no-gate`
forces all gates off.

**Refuses if**:
- No APPROVED verdicts
- A `RELEASE_GATE` repo has unverified changes since the last
  build
- `release_order` is empty or has cycles

**On rebase conflict**: see `.openspec/swarm/merge-conflict.md`.
The worktree is left mid-rebase; resolve per the decision
matrix, then re-run.

**Idempotency**: re-running after a partial failure is safe —
already-MERGED tasks are skipped.

See `.claude/commands/merge.md`.

---

## `/status [<FEATURE_ID>] [--all]`

Read-only. Aggregates `tasks.yaml`, handoffs, reviews, and
`git log` on each repo's default branch into one summary.

Use it:
- Before `/merge` to confirm the state machine is in a
  mergeable position
- After a session interrupt to figure out where you left off
- During a swarm run to monitor progress
- When a stakeholder asks "what's the state of feature X?"

Related: `collect-handoff.sh [--missing]` is a handoff-only
view.

See `.claude/commands/status.md`.

---

## `/hotfix <TASK-ID> <app-repo> <commit-sha> [-y]`

Skip the spec/plan/swarm chain. Retroactively document a commit
that is already on a business repo's default branch — a true
one-liner fix. No spec, no plan, no cross-repo coordination, no
release gate. Target: <15 min.

Writes a retrospective handoff + review file for the hotfix task,
records `HOTFIX-YYYYMMDD-NN` in `tasks.yaml`, and links the commit
SHA as the verification evidence. `-y` auto-confirms.

**Refuses if**:
- The task is not actually a one-liner (investigate → use `/spec`)
- The commit is not on the app repo's default branch
- The commit touches >2 repos or anything under `shared/`
- The repo's CI is currently red

**Post-hotfix checklist** (the command prints this):
- Follow-up spec?
- Regression test?
- Postmortem in `.openspec/handoff/HOTFIX-*/`?
- Update `release_order` to make this repo's path more visible?

See `.claude/commands/hotfix.md`.

---

## Custom commands

You can add your own. The format is:
- File: `.claude/commands/<name>.md`
- Frontmatter: optional
- Body: free-form prompt that Claude Code will execute when the
  user types `/<name> <args>`

Common custom commands teams add:
- `/demo <FEATURE>` — runs the smoke test suite
- `/blast-radius <TASK-ID>` — lists all tasks that depend on
  this one
- `/contract-diff` — shows the current `shared/` changes vs the
  last sync

Just write the markdown file; the commands/ folder is read at
Claude Code startup.
