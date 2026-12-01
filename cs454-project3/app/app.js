const http = require('http');
const os = require('os');
const net = require('net');

const port = Number(process.env.PORT || 3000);
const serviceName = process.env.SERVICE_NAME || 'compose-api';
const redisHost = process.env.REDIS_HOST || 'redis';
const redisPort = Number(process.env.REDIS_PORT || 6379);
let localCount = 0;

function redisCommand(command) {
  return new Promise((resolve, reject) => {
    console.log("Connecting to " + redisHost + ":" + redisPort);
    const socket = net.createConnection({ host: redisHost, port: redisPort });
    let data = '';

    socket.setTimeout(1500);
    socket.on('connect', () => socket.write(command + '\r\n'));
    socket.on('data', chunk => {
      data += chunk.toString();
      if (data.includes('\r\n')) {
        socket.end();
        resolve(data.trim());
      }
    });
    socket.on('timeout', () => socket.destroy(new Error('Redis timeout')));
    socket.on('error', reject);
  });
}

async function redisIncr(key) {
  const reply = await redisCommand(`INCR ${key}`);
  const match = reply.match(/^:(\d+)/);
  if (!match) {
    throw new Error(`Unexpected Redis reply: ${reply}`);
  }
  return Number(match[1]);
}

const server = http.createServer(async (req, res) => {
  localCount += 1;
  let redisCount = null;
  let redisError = null;

  try {
    redisCount = await redisIncr('requests');
  } catch (error) {
    redisError = error.message;
  }

  const body = {
    service: serviceName,
    hostname: os.hostname(),
    pid: process.pid,
    localCount,
    redisCount,
    redisHost,
    redisError,
    path: req.url,
    timestamp: new Date().toISOString()
  };

  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(body, null, 2));
});

server.listen(port, '0.0.0.0', () => {
  console.log(`${serviceName} listening on port ${port}`);
});
