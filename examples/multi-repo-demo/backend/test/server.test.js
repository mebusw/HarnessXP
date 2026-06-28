// test/server.test.js
//
// Smoke tests for the demo backend. Verifies the routes match
// the shape declared in ../../orchestrator/.openspec/shared/openapi.yaml.

import { test } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import app from '../src/server.js';

test('GET /api/health returns ok', async () => {
  const r = await request(app).get('/api/health');
  assert.equal(r.status, 200);
  assert.equal(r.body.status, 'ok');
  assert.ok(typeof r.body.version === 'string');
});

test('GET /api/tasks returns an array of Task', async () => {
  const r = await request(app).get('/api/tasks');
  assert.equal(r.status, 200);
  assert.ok(Array.isArray(r.body));
  assert.ok(r.body.length >= 1);
  for (const t of r.body) {
    assert.ok(typeof t.id === 'string');
    assert.ok(typeof t.title === 'string');
    assert.ok(['PROPOSED', 'IN_PROGRESS', 'REVIEWED', 'MERGED'].includes(t.status));
    assert.ok(typeof t.createdAt === 'string');
  }
});

test('POST /api/tasks creates a task', async () => {
  const r = await request(app)
    .post('/api/tasks')
    .send({ title: 'new task' });
  assert.equal(r.status, 201);
  assert.equal(r.body.title, 'new task');
  assert.equal(r.body.status, 'PROPOSED');
});

test('POST /api/tasks rejects empty title', async () => {
  const r = await request(app)
    .post('/api/tasks')
    .send({ title: '' });
  assert.equal(r.status, 400);
  assert.equal(r.body.code, 'invalid_input');
});

test('GET /api/tasks/:id returns the task or 404', async () => {
  const list = await request(app).get('/api/tasks');
  const id = list.body[0].id;
  const r = await request(app).get(`/api/tasks/${id}`);
  assert.equal(r.status, 200);
  assert.equal(r.body.id, id);

  const r404 = await request(app).get('/api/tasks/does-not-exist');
  assert.equal(r404.status, 404);
});
