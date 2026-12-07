# TASK_DEMO: plan

> **Status**: SIGNED_OFF
> **Author**: architect
> **Last updated**: 2026-06-28
> **Spec**: [./spec.md](./spec.md)

---

## Slicing rationale

The spec has 3 functional requirements, each touching one
repo. One task per FR, one repo per task. This is the smallest
plausible slicing; it's also the most pedagogical for a
demo.

In a real feature, you'd combine adjacent FRs to avoid
trivial tasks (e.g. if FR-2 and FR-3 both built the same list
component, you'd combine them under a single "task list
component" task shared between web and mobile — but mobile
and web are different repos, so the tasks stay split).

## Release order

1. **TASK_DEMO-001** in `backend` — implement `GET /api/tasks`
   - Touches FR-1
   - Modifies shared contract: yes (adds `/api/tasks` to
     `openapi.yaml`)
2. **TASK_DEMO-002** in `web` — fetch and render the list
   - Touches FR-2
   - Depends on: TASK_DEMO-001
3. **TASK_DEMO-003** in `mobile` — fetch and render the list
   - Touches FR-3
   - Depends on: TASK_DEMO-001

**Why this order**: backend first (the API must exist before
consumers can use it), then web and mobile can go in any
order. The release order above puts web before mobile; in
practice you can parallelize them with `--parallel`.

## Risk register

| Risk | Likelihood | Mitigation |
|---|---|---|
| Backend `GET /api/tasks` doesn't match `openapi.yaml` | low | The test in TASK_DEMO-001 asserts the contract shape |
| Web and mobile ship with different task field names | low | Both consume `shared/openapi.yaml`'s `Task` schema |
| Backend merge lands but the consumers' branches are stale | low | `release_blocker: true` on backend + `RELEASE_GATE=1` halts the orchestrator |

## Tasks (summary)

### TASK_DEMO-001: backend GET /api/tasks

- **Repo**: backend
- **Owner**: backend-coder
- **Depends on**: none
- **Allowed files**: 3 files
- **Estimated effort**: S

### TASK_DEMO-002: web task list

- **Repo**: web
- **Owner**: web-coder
- **Depends on**: TASK_DEMO-001
- **Allowed files**: 4 files
- **Estimated effort**: S

### TASK_DEMO-003: mobile task list

- **Repo**: mobile
- **Owner**: mobile-coder
- **Depends on**: TASK_DEMO-001
- **Allowed files**: 4 files
- **Estimated effort**: S

## Open questions for the human

- None. The slicing is straightforward.
