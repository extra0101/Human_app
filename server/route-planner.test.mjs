import assert from 'node:assert/strict';
import { once } from 'node:events';
import test from 'node:test';
import { createLiveService } from './live-service.mjs';
import { decodePolyline, GoogleTripPlanner, openForMeal, parseRoute, readTripInput } from './route-planner.mjs';

const minute = 60_000;
const departure = Date.parse('2026-11-30T19:00:00Z');
const location = { latitude: 47.558, longitude: -122.326 };
const walking = (duration) => ({
  travelMode: 'WALK', staticDuration: `${duration}s`,
  startLocation: { latLng: location }, endLocation: { latLng: location },
});
const bus = (start, end) => ({
  travelMode: 'TRANSIT',
  transitDetails: {
    stopDetails: {
      departureTime: new Date(start).toISOString(),
      arrivalTime: new Date(end).toISOString(),
      departureStop: { name: 'Beacon Hill Station' },
      arrivalStop: { name: 'S Jackson St' },
    },
    transitLine: { nameShort: '7', vehicle: { type: 'BUS' }, agencies: [{ name: 'Metro' }] },
  },
});
const route = (start, ride, fare) => ({
  duration: `${(ride + 9) * 60}s`,
  ...(fare ? { localizedValues: { transitFare: { text: fare } } } : {}),
  legs: [{ steps: [walking(120), walking(60), bus(start + 5 * minute, start + (ride + 5) * minute), walking(240)] }],
});

test('uses actual transit timestamps, merges walking steps, and exposes only source fares', () => {
  const plan = parseRoute(route(departure, 15, '$3'), departure);
  assert.equal(plan.arrival, departure + 24 * minute);
  assert.equal(plan.walkingMinutes, 7);
  assert.deepEqual(plan.legs.map((leg) => leg.minutes), [3, 15, 4]);
  assert.equal(plan.legs[1].departure, departure + 5 * minute);
  assert.equal(plan.legs[1].service, 'Bus 7');
  assert.equal(plan.legs[1].boardStop, 'Beacon Hill Station');
  assert.equal(plan.legs[1].agency, 'Metro');
  assert.equal(plan.legs[1].fare, '$3');
  assert.equal(parseRoute(route(departure, 15), departure).legs[1].fare, undefined);
  const multiRide = route(departure, 15, '$3');
  multiRide.legs[0].steps.push(bus(departure + 30 * minute, departure + 45 * minute));
  assert.equal(parseRoute(multiRide, departure).legs[1].fare, undefined);
});

test('decodes documented encoded polylines and drops malformed ones', () => {
  assert.deepEqual(decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@'), [
    { latitude: 38.5, longitude: -120.2 },
    { latitude: 40.7, longitude: -120.95 },
    { latitude: 43.252, longitude: -126.453 },
  ]);
  assert.deepEqual(decodePolyline('_p~'), []);
});

test('uses place-local current hours before regular hours and checks the entire meal', () => {
  const point = (hour) => ({ date: { year: 2026, month: 11, day: 30 }, hour, minute: 0 });
  const restaurant = {
    timeZone: { id: 'America/Los_Angeles' },
    currentOpeningHours: { periods: [{ open: point(10), close: point(12) }] },
    regularOpeningHours: { periods: [{ open: { day: 0 } }] },
  };
  assert.equal(openForMeal(restaurant, departure, 30, departure), true);
  assert.equal(openForMeal(restaurant, departure + 45 * minute, 30, departure), false);
  assert.equal(openForMeal({}, departure, 30, departure), null);
});

test('validates elapsed deadlines and bounds late departure against the current clock', () => {
  const payload = {
    origin: 'Sea-Tac Airport', destination: 'Shoreline',
    departure: new Date(departure).toISOString(),
    deadline: new Date(departure + 120 * minute).toISOString(),
  };
  const request = readTripInput(payload, departure);
  assert.equal(request.departure, departure + 30_000);
  assert.throws(() => readTripInput(payload, departure + 6 * minute));
  assert.throws(() => readTripInput({ ...payload, departure: '2026-11-30T11:00' }, departure));
  assert.throws(() => readTripInput({ ...payload, destination: ' sea-tac airport ' }, departure));
});

test('plans both transit halves and preserves unknown menu and transfer prices', async () => {
  const restaurant = {
    id: 'good',
    displayName: { text: 'Example lunch café' },
    rating: 4.4,
    servesVegetarianFood: true,
    websiteUri: 'https://example.com/menu',
    googleMapsUri: 'https://maps.google.com/?cid=123',
    formattedAddress: '2 Example St, Seattle, WA',
  };
  const allPlaces = [
    restaurant,
    { ...restaurant, id: 'closed', businessStatus: 'CLOSED_TEMPORARILY' },
    { ...restaurant, id: 'low-rating', rating: 3.9 },
  ];
  const calls = [];
  const planner = new GoogleTripPlanner({
    key: 'fake-test-key',
    fetcher: async (url, options) => {
      const body = JSON.parse(options.body);
      calls.push(body);
      if (url.includes('places.googleapis.com')) return Response.json({ places: allPlaces });
      const requestedStart = Date.parse(body.departureTime);
      const ride = body.origin.placeId ? 20 : body.destination.placeId ? 10 : 35;
      return Response.json({ routes: [route(requestedStart, ride, body.origin.placeId ? undefined : '$3')] });
    },
  });
  const filters = { diet: 'Vegetarian', maxPrice: 30, maxWalk: 25, maxAdded: 30, minRating: 4, mealMinutes: 30 };
  const request = {
    origin: 'Sea-Tac Airport', destination: 'Shoreline',
    departure, deadline: departure + 120 * minute, filters, now: departure,
    excludedPlaceIds: [],
  };
  const { candidates, normal } = await planner.plan(request);
  assert.equal(normal.arrival, departure + 44 * minute);
  assert.deepEqual(candidates.map(({ id }) => id), ['good']);
  const [meal] = candidates;
  assert.equal(meal.restaurant.price, null);
  assert.equal(meal.restaurant.menuUrl, 'https://example.com/menu');
  assert.equal(meal.restaurant.googleMapsUrl, 'https://maps.google.com/?cid=123');
  assert.match(meal.restaurant.evidence, /lists vegetarian food/);
  assert.equal(meal.mealArrival, departure + 19 * minute);
  assert.equal(meal.mealStopAfterLeg, 3);
  assert.equal(meal.arrival, departure + 78 * minute);
  assert.equal(meal.addedMinutes, 4);
  assert.equal(meal.journeyFare, '$3 to meal');
  assert.equal(calls.find((call) => call.origin?.placeId).departureTime, '2026-11-30T19:49:00.000Z');
  assert.deepEqual((await planner.plan({ ...request, excludedPlaceIds: ['good'] })).candidates, []);
});

test('plans a trip through the HTTP service and guards authorization, input and quota', async (t) => {
  const token = 'loopback-test-token-example';
  const calls = [];
  const planner = new GoogleTripPlanner({
    key: 'fake-test-key',
    fetcher: async (url, options) => {
      const body = JSON.parse(options.body);
      calls.push(url);
      assert.equal(options.headers['X-Goog-Api-Key'], 'fake-test-key');
      assert.equal(options.method, 'POST');
      if (url === 'https://places.googleapis.com/v1/places:searchNearby') {
        assert.match(options.headers['X-Goog-FieldMask'], /places\.googleMapsUri/);
        assert.deepEqual(body.includedTypes, ['restaurant']);
        assert.ok(body.locationRestriction.circle.radius > 0);
        return Response.json({ places: [{
          id: 'place-without-site',
          displayName: { text: 'Example café' },
          formattedAddress: '1 First Ave, Seattle, WA',
          attributions: [{ provider: 'Venue source', providerUri: 'https://example.com/source' }],
        }] });
      }
      assert.equal(url, 'https://routes.googleapis.com/directions/v2:computeRoutes');
      assert.equal(body.travelMode, 'TRANSIT');
      assert.match(options.headers['X-Goog-FieldMask'], /routes\.legs\.steps\.transitDetails\.stopDetails/);
      const ride = body.origin.placeId || body.destination.placeId ? 15 : 35;
      return Response.json({ routes: [route(Date.parse(body.departureTime), ride)] });
    },
  });
  const service = createLiveService({ planner, token, requestLimit: 1, clock: () => departure });
  const listening = once(service, 'listening');
  service.listen(0, '127.0.0.1');
  await listening;
  t.after(() => new Promise((resolve, reject) => service.close((error) => error ? reject(error) : resolve())));
  const base = `http://127.0.0.1:${service.address().port}`;
  const request = {
    origin: 'Beacon Hill Station, Seattle, WA',
    destination: 'Pike Place Market, Seattle, WA',
    departure: new Date(departure + minute).toISOString(),
    deadline: new Date(departure + 120 * minute).toISOString(),
    filters: { diet: 'Any', maxPrice: 30, maxWalk: 25, maxAdded: 30, minRating: 4, mealMinutes: 30 },
  };
  const sendPlan = (body, { authorized = true, contentType = 'application/json' } = {}) => fetch(`${base}/v1/plan`, {
    method: 'POST',
    headers: {
      'Content-Type': contentType,
      ...(authorized ? { Authorization: `Bearer ${token}` } : {}),
    },
    body,
  });
  const health = await fetch(`${base}/health`);
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { status: 'ok' });
  assert.equal((await sendPlan('{}', { authorized: false })).status, 401);
  assert.equal((await sendPlan('{}', { contentType: 'text/plain' })).status, 415);
  assert.equal((await sendPlan('{')).status, 400);
  assert.equal((await sendPlan('x'.repeat(8193))).status, 413);
  assert.equal((await sendPlan(JSON.stringify({ ...request, deadline: request.departure }))).status, 400);
  assert.equal(calls.length, 0);

  const response = await sendPlan(JSON.stringify(request), { contentType: 'application/json; charset=utf-8' });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('Cache-Control'), 'no-store');
  const { normal, candidates } = await response.json();
  assert.equal(normal.legs[1].service, 'Bus 7');
  assert.equal(candidates.length, 1);
  const { restaurant } = candidates[0];
  assert.equal(restaurant.menuUrl, null);
  const listing = new URL(restaurant.googleMapsUrl);
  assert.equal(listing.origin, 'https://www.google.com');
  assert.equal(listing.pathname, '/maps/search/');
  assert.equal(listing.searchParams.get('api'), '1');
  assert.equal(listing.searchParams.get('query_place_id'), 'place-without-site');
  assert.equal(listing.searchParams.get('query'), '1 First Ave, Seattle, WA');
  assert.deepEqual(restaurant.attributions, [{ provider: 'Venue source', url: 'https://example.com/source' }]);
  assert.equal(calls.length, 4);

  const capped = await sendPlan(JSON.stringify(request));
  assert.equal(capped.status, 429);
  assert.equal(capped.headers.get('Retry-After'), '60');
  assert.equal(calls.length, 4);
});
