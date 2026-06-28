// src/api.ts
//
// Thin fetch wrapper around the backend. Returns typed data.

import type { Task } from './types';

export async function listTasks(): Promise<Task[]> {
  const r = await fetch('/api/tasks');
  if (!r.ok) throw new Error(`listTasks failed: HTTP ${r.status}`);
  return r.json();
}
