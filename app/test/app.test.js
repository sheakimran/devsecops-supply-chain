import assert from 'node:assert/strict';
import test from 'node:test';
import request from 'supertest';

process.env.APP_VERSION = 'test';

const { app } = await import('../src/app.js');

test('health and readiness', async () => {
  const health = await request(app).get('/healthz').expect(200);
  assert.deepEqual(health.body, { status: 'ok' });
  const ready = await request(app).get('/readyz').expect(200);
  assert.deepEqual(ready.body, { status: 'ready' });
});

test('lists items', async () => {
  const response = await request(app).get('/api/items').expect(200);
  assert.equal(response.body.items.length >= 2, true);
});

test('creates an item', async () => {
  const response = await request(app).post('/api/items').send({ name: 'mouse' }).expect(201);
  assert.equal(response.body.name, 'mouse');
  assert.equal(typeof response.body.id, 'string');
});

test('rejects an invalid item', async () => {
  await request(app).post('/api/items').send({ name: '' }).expect(400);
  await request(app).post('/api/items').send({}).expect(400);
});

test('exposes RED metrics', async () => {
  await request(app).get('/api/items').expect(200);
  const response = await request(app).get('/metrics').expect(200);
  assert.match(response.text, /http_requests_total/);
  assert.match(response.text, /http_request_duration_seconds_bucket/);
});

test('returns JSON 404', async () => {
  const response = await request(app).get('/missing').expect(404);
  assert.equal(response.body.error, 'not found');
});
