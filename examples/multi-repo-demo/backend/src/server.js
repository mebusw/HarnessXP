// src/server.js
//
// Demo backend for HarnessSpec. Implements the routes declared
// in ../../orchestrator/.openspec/shared/openapi.yaml:
//   GET  /api/health
//   GET  /api/tasks
//   POST /api/tasks
//   GET  /api/tasks/:id
//
// Run: npm start
// Test: npm test

import express from 'express';
import { randomUUID } from 'node:crypto';

const app = express();
app.use(express.json());

// In-memory store. Real projects would use Postgres / Mongo.
const tasks = new Map();

function seed() {
  const now = new Date().toISOString();
  for (const t of [
    { title: 'Write the openapi.yaml', status: 'MERGED' },
    { title: 'Implement GET /api/tasks', status: 'IN_PROGRESS' },
    { title: 'Add task list to web', status: 'PROPOSED' },
    { title: 'Add task list to mobile', status: 'PROPOSED' },
  ]) {
    const id = randomUUID();
    tasks.set(id, { id, title: t.title, status: t.status, createdAt: now });
  }
}
seed();

// GET /api/health
app.get('/api/health', (_req, res) => {
  res.json({ status: 'ok', version: '0.1.0' });
});

// GET /api/tasks
app.get('/api/tasks', (_req, res) => {
  res.json(Array.from(tasks.values()));
});

// POST /api/tasks
app.post('/api/tasks', (req, res) => {
  const { title } = req.body ?? {};
  if (typeof title !== 'string' || title.length === 0 || title.length > 200) {
    return res.status(400).json({ code: 'invalid_input', message: 'title must be 1-200 chars' });
  }
  const id = randomUUID();
  const task = { id, title, status: 'PROPOSED', createdAt: new Date().toISOString() };
  tasks.set(id, task);
  res.status(201).json(task);
});

// GET /api/tasks/:id
app.get('/api/tasks/:id', (req, res) => {
  const task = tasks.get(req.params.id);
  if (!task) return res.status(404).json({ code: 'not_found', message: 'no such task' });
  res.json(task);
});

const PORT = process.env.PORT || 3000;
if (process.env.NODE_ENV !== 'test') {
  app.listen(PORT, () => {
    console.log(`demo backend listening on :${PORT}`);
  });
}

export default app;
