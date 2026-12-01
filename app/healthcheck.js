fetch('http://127.0.0.1:3000/healthz')
  .then((response) => {
    if (!response.ok) process.exit(1);
  })
  .catch(() => process.exit(1));
