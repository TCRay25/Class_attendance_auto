require('./src/utils/env.js');
const { startServer } = require('./src/server.js');

const port = process.env.PORT ? parseInt(process.env.PORT, 10) : 3000;
const host = process.env.HOST || '0.0.0.0';

startServer(port, host);
