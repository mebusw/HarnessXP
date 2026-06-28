# TASK_DEMO-002: Add task list page to web app

> **Feature**: TASK_DEMO
> **Owner**: web-coder
> **Repo**: web
> **Branch**: `feat/task-demo-002-list-page`
> **Depends on**: TASK_DEMO-001

---

## Goal

The web app's main page fetches the task list from the
backend and renders it.

## Allowed files

- `package.json` (add a `dev` proxy if needed; or document
  the API URL via env var)
- `src/App.tsx` (replace the placeholder with a real list)
- `src/types.ts` (the `Task` type, copied from `shared/`)
- `src/api.ts` (the fetch wrapper)

## What to build

### File: `src/types.ts`

```ts
export type TaskStatus = 'PROPOSED' | 'IN_PROGRESS' | 'REVIEWED' | 'MERGED';
export interface Task {
  id: string;
  title: string;
  status: TaskStatus;
  createdAt: string; // ISO
}
```

### File: `src/api.ts`

```ts
import type { Task } from './types';
export async function listTasks(): Promise<Task[]> {
  const r = await fetch('/api/tasks');
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  return r.json();
}
```

### File: `src/App.tsx`

A React component that calls `listTasks()` on mount and
renders the list. Empty state: "No tasks yet". Loading
state: a spinner.

## Shared contract reference

- **Reads**: `shared/openapi.yaml` — the `Task` schema
- **Writes**: none

## How to verify

```bash
cd ../web
npm install
npm run build
# manual: npm run dev, open http://localhost:5173
```

**Expected output**: `npm run build` succeeds. The dev
server shows the task list (assuming the backend is running
on `:3000` and the Vite proxy is set up).

## Definition of done

- [ ] Code is in the allowed files only.
- [ ] `npm run build` succeeds.
- [ ] `tsc --noEmit` is clean.
- [ ] Handoff written.
- [ ] Branch pushed.
