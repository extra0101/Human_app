import { timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { GoogleTripPlanner, RequestError, readTripInput } from './route-planner.mjs';

const port = Number(process.env.PORT || 8787);
const host = process.env.HOST || '127.0.0.1';
const configuredToken = Buffer.from(process.env.HUMAN_LIVE_ACCESS_TOKEN || '');
const allowedOrigin = process.env.HUMAN_LIVE_WEB_ORIGIN;
const requestLimit = Number(process.env.HUMAN_LIVE_REQUESTS_PER_MINUTE || 20);
if (!Number.isInteger(port) || port < 1 || port > 65535 ||
    configuredToken.length < 16 || !Number.isInteger(requestLimit) || requestLimit < 1) {
  throw new Error('Check PORT, HUMAN_LIVE_ACCESS_TOKEN (at least 16 bytes), and the request limit.');
}
const planner = new GoogleTripPlanner({ key: process.env.GOOGLE_MAPS_API_KEY });
const server = createServer();
const startTimes = [];
let inFlight = 0;

function send(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(JSON.stringify(data));
}

function validToken(header) {
  if (typeof header !== 'string' || !header.startsWith('Bearer ')) return false;
  const candidate = Buffer.from(header.slice(7));
  return candidate.length === configuredToken.length && timingSafeEqual(candidate, configuredToken);
}

async function readJson(req) {
  // Reject oversized inputs before retaining them in memory.
  if (Number(req.headers['content-length']) > 8192) {
    req.resume();
    throw new RequestError('The trip request is too large.', 413);
  }
  const chunks = [];
  let total = 0;
  for await (const chunk of req.iterator({ destroyOnReturn: false })) {
    total += chunk.length;
    if (total > 8192) {
      req.resume();
      throw new RequestError('The trip request is too large.', 413);
    }
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
      throw new Error('Expected an object');
    }
    return body;
  } catch {
    throw new RequestError('The trip request is invalid.');
  }
}

function letThrough(req, res) {
  if (req.headers.origin && req.headers.origin === allowedOrigin) {
    res.setHeader('Access-Control-Allow-Origin', allowedOrigin);
    res.setHeader('Vary', 'Origin');
    if (req.method === 'OPTIONS' && req.url === '/v1/plan') {
      res.writeHead(204, {
        'Access-Control-Allow-Methods': 'POST',
        'Access-Control-Allow-Headers': 'Authorization, Content-Type',
      });
      res.end();
      return false;
    }
  }
  if (req.method === 'GET' && req.url === '/health') {
    send(res, 200, { status: 'ok' });
    return false;
  }
  if (req.method !== 'POST' || req.url !== '/v1/plan') {
    send(res, 404, { error: 'Endpoint was not found.' });
    return false;
  }
  if (!validToken(req.headers.authorization)) {
    send(res, 401, { error: 'Live access is unavailable. Check the study build configuration.' });
    return false;
  }
  if (req.headers['content-type']?.split(';')[0].toLowerCase() !== 'application/json') {
    send(res, 415, { error: 'Send the trip request as JSON.' });
    return false;
  }
  return true;
}

server.on('request', async (req, res) => {
  if (!letThrough(req, res)) {
    req.resume();
    return;
  }
  try {
    const now = Date.now();
    const input = readTripInput(await readJson(req), now);
    while (startTimes[0] < now - 60_000) startTimes.shift();
    if (inFlight >= 3 || startTimes.length >= requestLimit) {
      send(res, 429, { error: 'Live search is busy. Try again in a minute.' });
      return;
    }
    startTimes.push(now);
    inFlight += 1;
    try {
      const result = await planner.plan(input);
      send(res, 200, result);
    } finally {
      inFlight -= 1;
    }
  } catch (error) {
    if (error instanceof RequestError) {
      send(res, error.status, { error: error.message });
    } else {
      // Do not log trip locations, upstream responses or authentication headers.
      console.error(`Live planning failure (${error.name || 'Error'}).`);
      send(res, 502, { error: 'Live data is temporarily unavailable. Try again in a moment.' });
    }
  }
});
server.requestTimeout = 35_000;
server.headersTimeout = 10_000;
server.listen(port, host, () => console.log(`Human_app live service listening on ${host}:${port}`));
