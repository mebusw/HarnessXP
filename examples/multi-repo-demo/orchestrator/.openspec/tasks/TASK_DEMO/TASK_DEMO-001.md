# TASK_DEMO-001: Add GET /api/tasks endpoint

> **Feature**: TASK_DEMO
> **Owner**: backend-coder
> **Repo**: backend
> **Branch**: `feat/task-demo-001-list-endpoint`
> **Depends on**: none

---

## Goal

The backend exposes `GET /api/tasks` returning a list of
`Task` objects, matching the shape in `shared/openapi.yaml`.

## Allowed files

- `package.json` (add a test runner if not already present)
- `src/server.js` (add the route)
- `test/tasks.test.js` (the new test)

## What to build

### File: `src/server.js`

Add a route handler:

```js
app.get('/api/tasks', (req, res) => {
  res.json(store.list());
});
```

Where `store.list()` returns `Task[]` per the shared contract.
For the demo, an in-memory store with 3 hardcoded tasks is
fine.

### File: `test/tasks.test.js`

A supertest-style test that asserts:
- `GET /api/tasks` returns 200
- The response is an array
- Each item has `id`, `title`, `status`, `createdAt` (matching
  the schema)

## Shared contract reference

- **Reads**: `shared/openapi.yaml` — the `Task` schema, the
  `TaskInput` schema (not used here, but listed for context),
  the `/api/tasks` GET endpoint definition
- **Writes**: none (this task does not edit `shared/`; the
  shared file already lists `/api/tasks`)

## How to verify

```bash
cd ../backend
npm install
npm test
```

**Expected output**: all tests pass. Specifically the new
`GET /api/tasks` test.

## Definition of done

- [ ] Code is in the allowed files only.
- [ ] `npm test` passes.
- [ ] The route returns the shape from `shared/openapi.yaml`.
- [ ] Handoff written to
  `.openspec/handoff/TASK_DEMO/TASK_DEMO-001.md`.
- [ ] Branch pushed to `origin/feat/task-demo-001-list-endpoint`.
