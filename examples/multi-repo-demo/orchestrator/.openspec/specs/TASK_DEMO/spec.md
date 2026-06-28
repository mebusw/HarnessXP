# TASK_DEMO: spec

> **Status**: SIGNED_OFF
> **Author**: architect
> **Last updated**: 2026-06-28

---

## Goal

Let users see a list of tasks in the web app and the mobile
app, sourced from a backend service.

## Users & scenarios

### Scenario 1: Web user lists tasks

- **As a** web user
- **I want to** open the app and see the current task list
- **So that** I know what's in flight

**Acceptance**:
- The page loads in <2s on a fresh browser
- I see a list of `{id, title, status}` rows
- Empty state shows "No tasks yet"

### Scenario 2: Mobile user lists tasks

- **As a** mobile user
- **I want to** open the app and see the same task list
- **So that** I have parity with the web

**Acceptance**:
- The screen renders the task list
- It uses the shared `Task` type from `shared/openapi.yaml`
- It talks to the backend over HTTP (the API URL is in the
  app config)

## Functional requirements

1. **FR-1**: Backend exposes `GET /api/tasks` returning
   `Task[]`.
2. **FR-2**: Web app fetches `GET /api/tasks` on mount and
   renders the list.
3. **FR-3**: Mobile app fetches `GET /api/tasks` on mount and
   renders the list.

## Out of scope

- Creating, editing, or deleting tasks
- Authentication
- Pagination
- Real-time updates

## Open questions

- None for the demo. In a real feature, the architect would
  list anything unresolved.

## References

- `shared/openapi.yaml` — the API contract
