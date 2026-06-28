<!--
  Template: task.md  (one file per task)
  Path:     .openspec/tasks/<FEATURE>/<TASK-ID>.md
  Owner:    architect (writes it); worker (reads it)
  Invoked:  by launch-agents.sh; passed to the subagent as the task
-->

# <TASK-ID>: <title>

> **Feature**: <FEATURE>
> **Owner**: <agent name, e.g. backend-coder>
> **Repo**: <repo name from harnessspec.yml>
> **Branch**: `feat/<feature>-<NNN>-<short-slug>`
> **Depends on**: <list of TASK-IDs, or "none">

---

## Goal

<One sentence: what this task delivers, in business terms.>

## Allowed files

<The worker may ONLY touch these files. If the worker needs to
touch something else, it writes a `## Risks` in the handoff and
exits — it does not edit.>

- `<path/to/file.ext>`
- `<path/to/another.ext>`
- `<path/to/test.ext>`

**Why this boundary**: <one sentence explaining the constraint, so
the worker doesn't try to "helpfully" expand the scope.>

## What to build

<Specific, with file paths. The worker reads this and the existing
code, and writes the change.>

### File: `<path/to/file.ext>`

<Description of the change. Reference the shared contract file by
name.>

### File: `<path/to/another.ext>`

<...>

## Shared contract reference

<If this task reads from or writes to `shared/`, name the file.>

- **Reads**: `shared/<file>` — fields X, Y, Z
- **Writes**: `shared/<file>` — only if architect-flagged; otherwise
  this section is "no shared writes".

If the contract shape doesn't match the code you need to write,
**stop**. Write a `## Risks` note in the handoff and exit. Do not
edit `shared/` — the architect owns it.

## How to verify

<The exact command a worker should run to prove the change works.
The reviewer will re-run it.>

```bash
cd <worktree-path>
<command>
```

**Expected output**: <what success looks like, in 1-2 lines.>

## Definition of done

<3-5 bullets, testable.>

- [ ] Code is in the allowed files only.
- [ ] `<test command>` passes.
- [ ] No new lint errors.
- [ ] Handoff written to `.openspec/handoff/<FEATURE>/<TASK-ID>.md`.
- [ ] Branch pushed to `origin/<branch>`.

## Notes for the worker

<Optional. Free-form: hints, gotchas, links. The worker reads but
is not bound by opinions here — only by "Allowed files" and
"Definition of done".>

- <note>
- <note>
