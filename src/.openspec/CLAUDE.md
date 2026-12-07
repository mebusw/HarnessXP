# .openspec/ inner constitution (orchestrator only)

> This file constrains the contents of `.openspec/` inside the
> orchestrator repo. **Business repos do not have `.openspec/`** —
> they only have their own `CLAUDE.md` (from `src/templates/`).

---

## 1. File naming

**Strict**: `tasks/<FEATURE>/<TASK-ID>.md`, `handoff/<FEATURE>/<TASK-ID>.md`,
`reviews/<FEATURE>/<TASK-ID>.md`. The task ID is the only thing in
the filename. Owner information lives in the file body under
`## Owner`.

| Allowed | Forbidden |
| --- | --- |
| `tasks/AUTH/AUTH-001.md` | `tasks/AUTH/AUTH-001-arch.md` |
| `handoff/PAYMENT/PAYMENT-006.md` | `handoff/PAYMENT/PAYMENT-006-api.md` |
| `reviews/ORDER/ORDER-008.md` | `reviews/ORDER/ORDER-008-review.md` |

The single allowed exception is **`-plan.md`** — used when the
architect delivers a plan-level supplementary handoff alongside the
implementation handoff for the same task:

- `handoff/AUTH/AUTH-001.md` (implementation handoff from backend-coder)
- `handoff/AUTH/AUTH-001-plan.md` (architect's plan delta)

**Why** (from production incidents): `merge-all.sh` and
`collect-handoff.sh` look up files by `<TASK-ID>.md`. Owner-suffixes
cause silent failures — the script can't find the file, the merge
record doesn't get appended, the human notices a week later.

`bin/lint` enforces this. CI blocks PRs that introduce owner-suffixes.

Branch names are exempt — `feat/auth-001-arch` is fine (renaming a
branch rewrites git log).

---

## 2. Status machine

4 fixed states. **Each transition is owned by exactly one tool** —
this is the load-bearing design.

| Transition | Owner | Where |
| --- | --- | --- |
| (created) → PROPOSED | `/plan` | `commands/plan.md` |
| PROPOSED → IN_PROGRESS | `launch-agents.sh` | `swarm/launch-agents.sh` |
| IN_PROGRESS → REVIEWED | reviewer agent | `agents/reviewer.md` |
| REVIEWED → MERGED | `merge-all.sh` | `swarm/merge-all.sh` |
| REVIEWED → IN_PROGRESS (rollback) | reviewer agent | `agents/reviewer.md` |

**No BLOCKED state.** When a task is genuinely stuck, mark it
REQUEST_CHANGES in the review and write the explanation in the
handoff body. Adding more states (DONE / COMPLETED / FINISHED /
BLOCKED) is a known anti-pattern — they get used inconsistently
across tasks and the state machine becomes undebuggable.

---

## 3. Shared contract ownership

`.openspec/shared/` is the single source of truth for cross-repo
contracts. It contains (typical set, configurable in
`HarnessXP.yml > shared_contracts`):

- `openapi.yaml` — HTTP API surface
- `types.ts` — TypeScript types derived from openapi.yaml
- `config.schema.json` — runtime config schema

**The architect agent is the sole writer.** Every other agent (and
every human) is read-only. Business repos pull these files via
`sync-shared.sh`. If a business repo has hand-edited its copy, the
next sync will overwrite it — that's intentional.

---

## 4. `tasks.yaml` schema

```yaml
# status enum (4 fixed values, see section 2):
#   PROPOSED      — created, no agent dispatched
#   IN_PROGRESS   — agent launched, handoff pending
#   REVIEWED      — APPROVED by reviewer, ready to merge
#   MERGED        — landed in <repo>/<default-branch>

- id: AUTH-001                # required, unique, <FEATURE>-<SEQ>
  feature: AUTH               # required, matches plans/ and handoff/ dir
  owner: architect            # required, agent role name (see agents.yaml)
  app_repo: orchestrator      # required: orchestrator | <repo-name-from-config>
  branch: feat/auth-001-arch  # required for workers; null for umbrella/retroactive
  worktree: wt-auth-001       # required for workers; null for umbrella/retroactive
  task_file: .openspec/tasks/AUTH/AUTH-001.md   # required
  depends_on: []              # optional, list of task IDs
  status: PROPOSED            # required
  allowed_files:              # optional, glob-restricted writes
    - ".openspec/shared/**"
    - ".openspec/specs/**"
```

`bin/lint` validates this against the schema. Add fields by editing
the schema in `schemas/tasks.schema.json` and re-running lint.

---

## 5. What lives where

| Path | Written by | Read by |
| --- | --- | --- |
| `.openspec/specs/<FEATURE>.md` | human | architect |
| `.openspec/plans/<FEATURE>-plan.md` | architect | human, reviewer |
| `.openspec/tasks/<FEATURE>/<TASK-ID>.md` | architect | the assigned subagent |
| `.openspec/handoff/<FEATURE>/<TASK-ID>.md` | subagent | master + reviewer |
| `.openspec/handoff/<FEATURE>/<TASK-ID>-plan.md` | architect | reviewer (optional) |
| `.openspec/reviews/<FEATURE>/<TASK-ID>.md` | reviewer | merger (`merge-all.sh`) |
| `.openspec/shared/openapi.yaml` | architect | everyone (read-only) |
| `.openspec/registry/tasks.yaml` | master / architect | all 4 swarm scripts |
| `.openspec/registry/agents.yaml` | master | `launch-agents.sh` |
| `.openspec/registry/contract-checklist.yaml` | reviewer | reviewer, master |
| `.openspec/swarm/*.sh` | master | anyone |
| `.openspec/templates/*` | master | `/plan`, `/spec` |
