# harnessspec-demo-backend

A tiny Node.js + Express backend for the HarnessSpec 3-repo
demo. Exposes 4 routes per `../orchestrator/.openspec/shared/openapi.yaml`:

- `GET /api/health`
- `GET /api/tasks`
- `POST /api/tasks`
- `GET /api/tasks/:id`

## Run

```bash
npm install
npm start         # listens on :3000
```

## Test

```bash
npm test
```

## Where this fits

This is one of the 3 business repos in the demo. The
orchestrator (in the sibling `../orchestrator/`) is the
source of truth; this repo just implements the routes.

A real HarnessSpec adoption would have a `CLAUDE.md` here
telling the agent what this repo is. For the demo we skip
that — see `../../src/templates/CLAUDE.md.tmpl` for what it
would look like.
