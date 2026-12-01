import express from 'express';
import helmet from 'helmet';
import client from 'prom-client';

export const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequests = new client.Counter({
  name: 'http_requests_total',
  help: 'HTTP requests by method, route and status',
  labelNames: ['method', 'route', 'status'],
  registers: [register],
});

const httpDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'route'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2],
  registers: [register],
});

const items = [
  { id: '1', name: 'keyboard', price: 79.0 },
  { id: '2', name: 'monitor', price: 249.0 },
];

export const app = express();
app.disable('x-powered-by');
app.use(helmet());
app.use(express.json({ limit: '16kb' }));

app.use((req, res, next) => {
  const start = process.hrtime.bigint();
  res.on('finish', () => {
    const route = req.route?.path ?? 'unmatched';
    const seconds = Number(process.hrtime.bigint() - start) / 1e9;
    httpRequests.labels(req.method, route, String(res.statusCode)).inc();
    httpDuration.labels(req.method, route).observe(seconds);
  });
  next();
});

app.get('/', (req, res) => {
  res.json({ service: 'devsecops-supply-chain', version: process.env.APP_VERSION ?? 'local' });
});

app.get('/healthz', (req, res) => {
  res.json({ status: 'ok' });
});

app.get('/readyz', (req, res) => {
  res.json({ status: 'ready' });
});

app.get('/api/items', (req, res) => {
  res.json({ items });
});

app.post('/api/items', (req, res) => {
  const name = req.body?.name;
  if (typeof name !== 'string' || name.trim().length < 1 || name.trim().length > 80) {
    return res.status(400).json({ error: 'name must be a string between 1 and 80 characters' });
  }
  const item = { id: String(items.length + 1), name: name.trim(), price: 0 };
  items.push(item);
  return res.status(201).json(item);
});

app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.send(await register.metrics());
});

app.use((req, res) => {
  res.status(404).json({ error: 'not found' });
});

app.use((err, req, res, next) => {
  console.error(JSON.stringify({ level: 'error', message: err.message, path: req.path }));
  res.status(500).json({ error: 'internal_error' });
});
