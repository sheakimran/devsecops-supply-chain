import { app } from './app.js';

const port = Number(process.env.PORT ?? 3000);
const server = app.listen(port, '0.0.0.0', () => {
  console.log(JSON.stringify({ level: 'info', message: 'listening', port }));
});

function shutdown(signal) {
  console.log(JSON.stringify({ level: 'info', message: 'shutting down', signal }));
  server.close((err) => {
    if (err) {
      console.error(JSON.stringify({ level: 'error', message: err.message }));
      process.exit(1);
    }
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
