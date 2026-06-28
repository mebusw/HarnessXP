# The 4-state machine, in depth

> Every task moves through exactly 4 states. This document
> explains why, what each state means, and what is and isn't
> allowed in each.

---

## 1. The states

| State         | Meaning                                        | Set by                   |
|---------------|------------------------------------------------|--------------------------|
| `PROPOSED`    | Architect has written the task, nothing started | architect (via `/plan`)  |
| `IN_PROGRESS` | A worker is working (or has worked) on the task | `launch-agents.sh`       |
| `REVIEWED`    | Worker has handed off; reviewer hasn't run yet | `launch-agents.sh`       |
| `MERGED`      | Merged into the default branch                 | `merge-all.sh`           |

There is **no BLOCKED** state. "Blocked" is encoded in the
handoff file's `## Status: BLOCKED_ON_BUG` line. The state
machine stays at IN_PROGRESS until the worker fixes the blocker.

There is **no REJECTED** state. The reviewer writes
`REQUEST_CHANGES`, and the script rolls the status back to
IN_PROGRESS for rework.

There is **no ABANDONED** state. To abandon a task, delete the
row from `tasks.yaml`. The state machine doesn't model the
"give up" case because it's a human decision, not a tool
transition.

---

## 2. The transitions, in detail

### 2.1 (created) → PROPOSED

Who: the architect, by appending to `tasks.yaml`.

What triggers it: human runs `/plan <FEATURE>`.

What the script does: nothing. The architect writes YAML. There
is no script here because the act of writing the task file IS
the act of proposing it. There's nothing to validate; the
human will read the plan.

### 2.2 PROPOSED → IN_PROGRESS

Who: `launch-agents.sh`.

What triggers it: a subagent is dispatched.

The script:
1. Reads `tasks.yaml`, filters to PROPOSED tasks
2. For each task, checks `depends_on` — all deps must be MERGED
3. For each ready task, dispatches the subagent
4. Flips status → IN_PROGRESS

The script never re-validates a task that is already
IN_PROGRESS. If you run `launch-agents.sh` twice, the second
run is a no-op for that task.

### 2.3 IN_PROGRESS → REVIEWED

Who: `launch-agents.sh`.

What triggers it: the handoff file appears at
`.openspec/handoff/<FEATURE>/<TASK-ID>.md`.

The script polls for the file. When it appears, the script:
1. Reads the handoff's `## Status:` field
2. If `READY_FOR_REVIEW` → flips status to REVIEWED
3. If `BLOCKED` or `BLOCKED_ON_BUG` → status stays at
   IN_PROGRESS; the human is expected to investigate
4. The `## Status:` field is the worker's report; the state
   machine's status is the script's verdict

This separation is load-bearing. The worker can say "I'm done"
or "I'm stuck" in the handoff, but the state machine is
authoritative.

### 2.4 REVIEWED → IN_PROGRESS (rollback)

Who: `merge-all.sh` (driven by the reviewer's verdict).

What triggers it: the reviewer writes a verdict file with
`**Verdict**: REQUEST_CHANGES`.

The script:
1. Reads the verdict file
2. Rolls the status back to IN_PROGRESS
3. The task's handoff file is updated with a "reviewer
   requested changes" note
4. The next `launch-agents.sh` re-dispatches the worker (the
   required-changes list is appended to the task file)

This is the rework loop. It's explicit and visible: every
REVIEWED → IN_PROGRESS transition is recorded in the merge log.

### 2.5 REVIEWED → MERGED

Who: `merge-all.sh`.

What triggers it: the reviewer writes a verdict file with
`**Verdict**: APPROVED` (or `APPROVED_WITH_FOLLOWUPS`).

The script:
1. Re-reads the verdict
2. Rebases the feature branch on the repo's current default
3. Merges with `--no-ff`
4. **Phantom-merge guard**: `git merge-base --is-ancestor`
5. Optional build_check
6. Cleans up the worktree
7. Appends `--- Merged at: <sha> ---` to the handoff
8. Flips status to MERGED
9. Adds `last_verification` to the task

This is the only path to MERGED. There is no `--force` path,
no admin override, no "I'm in a hurry" branch. If you want
something merged, write `APPROVED`.

---

## 3. Why each transition is tool-owned

Consider the alternative: humans edit `status:` directly. Then:

- Two humans edit at the same time → conflict in the YAML
- A human forgets to update status → script can't tell what's
  done
- A human updates status without doing the actual work → silent
  corruption of the state

The tool-ownership rule means:
- The state is **derived from observable signals** (handoff
  file exists, verdict file exists, merge commit exists)
- The state is **monotonic** for forward progress (PROPOSED →
  IN_PROGRESS → REVIEWED → MERGED, never skip)
- Every transition has a log entry, so you can audit
  "who said this was done when"

---

## 4. What the state does NOT tell you

- **It doesn't tell you the work is good.** `MERGED` means the
  reviewer approved it, not that the code is bug-free. The
  reviewer is one pair of eyes. Your CI is the next gate.
- **It doesn't tell you what's deployed.** MERGED ≠ deployed.
  HarnessSpec stops at merge.
- **It doesn't tell you the task is "really" done.** The
  worker may have written a handoff that says READY_FOR_REVIEW
  but the diff is empty (a bug we have not fully defended
  against — the reviewer's job to catch).

---

## 5. State and the cross-repo write boundary

The state machine and the write boundary are the two load-bearing
conventions. They reinforce each other:

- A worker cannot write to `tasks.yaml` (only the script can),
  so the worker can't fake their way to MERGED.
- The architect cannot write to a business repo (only workers
  can), so the architect can't accidentally fix a worker's bug
  and then mark it done.

If you ever feel the urge to break either rule, write a
`## Risks` in the handoff and route it to the human. The
state machine is a contract; breaking the contract should be
explicit, never silent.

---

## 6. Edge cases

### 6.1 Two tasks in the same FEATURE, different repos

Standard case. Each task has its own status. They may be in
different states at the same time (e.g. TASK-001 is MERGED
while TASK-002 is still IN_PROGRESS).

### 6.2 Two tasks in the same FEATURE, same repo

Allowed but discouraged. If both touch the same file, the
worker for TASK-002 must rebase onto TASK-001's branch before
their handoff lands. The release order in `harnessspec.yml`
should make this explicit.

### 6.3 A task that the worker can't finish

Worker writes `## Status: BLOCKED_ON_BUG` in the handoff. The
state stays IN_PROGRESS. The human reads the handoff, decides:
fix the bug (and tell the worker to retry) or amend the task
(and re-dispatch).

### 6.4 A task the reviewer can't decide on

Reviewer writes `## Verdict: CONFLICT_OF_INTEREST` (we don't
have a script for this yet — it's a human-only escape hatch).
Human reassigns.

### 6.5 The orchestrator itself needs a change

The orchestrator is just a git repo. Make the change on a
branch, get it reviewed (in the normal GitHub way), merge. No
HarnessSpec machinery needed for self-modification.
