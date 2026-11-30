import { timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { RequestError, readTripInput } from './route-planner.mjs';

const maxBodyBytes = 8192;
const maxInFlight = 3;
const rateWindowMs = 60_000;

function send(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(JSON.stringify(data));
}

function validToken(header, expected) {
  if (typeof header !== 'string' || !header.startsWith('Bearer ')) return false;
  const candidate = Buffer.from(header.slice(7));
  return candidate.length === expected.length && timingSafeEqual(candidate, expected);
}

async function readJson(req) {
  if (Number(req.headers['content-length']) > maxBodyBytes) {
    req.resume();
    throw new RequestError('The trip request is too large.', 413);
  }
  const chunks = [];
  let total = 0;
  for await (const chunk of req.iterator({ destroyOnReturn: false })) {
    total += chunk.length;
    if (total > maxBodyBytes) {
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

function acceptPlanRequest(req, res, token, allowedOrigin) {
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
  if (!validToken(req.headers.authorization, token)) {
    send(res, 401, { error: 'Live access is unavailable. Check the study build configuration.' });
    return false;
  }
  if (req.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json') {
    send(res, 415, { error: 'Send the trip request as JSON.' });
    return false;
  }
  return true;
}

export function createLiveService({ planner, token, allowedOrigin, requestLimit = 20, clock = Date.now }) {
  const expectedToken = Buffer.from(token ?? '');
  if (expectedToken.length < 16 || !Number.isInteger(requestLimit) || requestLimit < 1) {
    throw new Error('Check HUMAN_LIVE_ACCESS_TOKEN (at least 16 bytes) and the request limit.');
  }
  const startTimes = [];
  let inFlight = 0;
  const server = createServer(async (req, res) => {
    if (!acceptPlanRequest(req, res, expectedToken, allowedOrigin)) {
      req.resume();
      return;
    }
    try {
      const body = await readJson(req);
      const now = clock();
      const input = readTripInput(body, now);
      while (startTimes[0] <= now - rateWindowMs) startTimes.shift();
      if (inFlight >= maxInFlight || startTimes.length >= requestLimit) {
        res.setHeader('Retry-After', '60');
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
        // Keep locations, upstream responses and credentials out of server logs.
        console.error('Live planning failure.');
        send(res, 502, { error: 'Live data is temporarily unavailable. Try again in a moment.' });
      }
    }
  });
  server.requestTimeout = 35_000;
  server.headersTimeout = 10_000;
  return server;
}
