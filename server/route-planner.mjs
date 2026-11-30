const routesEndpoint = 'https://routes.googleapis.com/directions/v2:computeRoutes';
const placesEndpoint = 'https://places.googleapis.com/v1/places:searchNearby';
const veganRestaurantType = 'vegan_restaurant';
const minute = 60_000;
const day = 24 * 60 * minute;

const routeFields = [
  'routes.duration',
  'routes.polyline.encodedPolyline',
  'routes.localizedValues.transitFare',
  'routes.travelAdvisory.transitFare',
  'routes.legs.steps.staticDuration',
  'routes.legs.steps.travelMode',
  'routes.legs.steps.startLocation.latLng',
  'routes.legs.steps.endLocation.latLng',
  'routes.legs.steps.polyline.encodedPolyline',
  'routes.legs.steps.transitDetails.stopDetails',
  'routes.legs.steps.transitDetails.transitLine',
].join(',');

const placeFields = [
  'id', 'displayName', 'businessStatus', 'formattedAddress', 'location',
  'websiteUri', 'googleMapsUri', 'rating', 'servesVegetarianFood', 'types',
  'priceRange', 'currentOpeningHours.periods', 'regularOpeningHours.periods',
  'timeZone.id', 'utcOffsetMinutes', 'attributions',
].map((name) => `places.${name}`).join(',');

export class RequestError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

function utcTimestamp(value) {
  if (typeof value !== 'string' || !/T.*(?:Z|[+-]\d{2}:\d{2})$/i.test(value)) {
    return NaN;
  }
  return Date.parse(value);
}

export function readTripInput(body, now = Date.now()) {
  const { origin, destination, filters } = body ?? {};
  for (const value of [origin, destination]) {
    if (typeof value !== 'string' || value.trim().length < 2 ||
        value.length > 180 || /[\x00-\x1f\x7f]/.test(value)) {
      throw new RequestError('Enter a valid starting point and destination.');
    }
  }
  if (origin.trim().toLowerCase() === destination.trim().toLowerCase()) {
    throw new RequestError('Enter two different places.');
  }
  const requestedDeparture = utcTimestamp(body.departure);
  const deadline = utcTimestamp(body.deadline);
  if (!Number.isFinite(requestedDeparture) || !Number.isFinite(deadline) ||
      requestedDeparture + 5 * minute < now || requestedDeparture > now + 90 * day ||
      deadline <= Math.max(now, requestedDeparture) || deadline - requestedDeparture > day) {
    throw new RequestError('Choose a future departure and a deadline within 24 hours.');
  }
  if (filters != null) {
    const limits = {
      maxPrice: [0, 1_000],
      maxWalk: [0, 240],
      maxAdded: [0, 360],
      minRating: [0, 5],
      mealMinutes: [5, 240],
    };
    if (typeof filters.diet !== 'string' || filters.diet.length > 60) {
      throw new RequestError('Choose a valid meal preference.');
    }
    for (const [field, [minimum, maximum]] of Object.entries(limits)) {
      const value = filters[field];
      if (!Number.isFinite(value) || value < minimum || value > maximum ||
          (field !== 'minRating' && !Number.isInteger(value))) {
        throw new RequestError('Choose valid meal and trip limits.');
      }
    }
  }
  // Give Google a future timestamp even when the selected departure is "now".
  return {
    origin: origin.trim(), destination: destination.trim(),
    departure: Math.max(now + 30_000, requestedDeparture),
    deadline, filters, now,
    excludedPlaceIds: Array.isArray(body.excludedPlaceIds)
      ? body.excludedPlaceIds.filter((id) => typeof id === 'string').slice(0, 12)
      : [],
  };
}

function seconds(value) {
  if (typeof value !== 'string' || !/^\d+(\.\d+)?s$/.test(value)) return null;
  return Number(value.slice(0, -1));
}

export function decodePolyline(encoded) {
  if (typeof encoded !== 'string') return [];
  const result = [];
  let index = 0;
  let latitude = 0;
  let longitude = 0;
  function readDelta() {
    let value = 0;
    for (let shift = 0; shift <= 30 && index < encoded.length; shift += 5) {
      const code = encoded.charCodeAt(index++) - 63;
      if (code < 0 || code > 63) return null;
      value |= (code & 31) << shift;
      if (code < 32) return (value & 1) ? ~(value >> 1) : value >> 1;
    }
    return null;
  }
  while (index < encoded.length) {
    const latDelta = readDelta();
    const lngDelta = readDelta();
    if (latDelta == null || lngDelta == null) return [];
    latitude += latDelta;
    longitude += lngDelta;
    if (Math.abs(latitude) > 9_000_000 || Math.abs(longitude) > 18_000_000) return [];
    result.push({ latitude: latitude / 100_000, longitude: longitude / 100_000 });
  }
  return result;
}

function isPoint(point) {
  return point && Number.isFinite(point.latitude) && Number.isFinite(point.longitude);
}

export function distanceBetween(a, b) {
  const rad = Math.PI / 180;
  const lat = (b.latitude - a.latitude) * rad;
  const lng = (b.longitude - a.longitude) * rad;
  const h = Math.sin(lat / 2) ** 2 +
    Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) * Math.sin(lng / 2) ** 2;
  return 12_742_000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

export function sampleRoute(points) {
  if (!points.length) return [];
  const cumulative = [0];
  for (let i = 1; i < points.length; i++) {
    cumulative.push(cumulative[i - 1] + distanceBetween(points[i - 1], points[i]));
  }
  const totalDistance = cumulative.at(-1);
  if (totalDistance === 0) return [points[0]];

  const samples = [];
  for (const position of [0.2, 0.5, 0.8]) {
    const target = totalDistance * position;
    const right = cumulative.findIndex((distance) => distance >= target);
    const start = points[right - 1];
    const end = points[right];
    const fraction = (target - cumulative[right - 1]) / (cumulative[right] - cumulative[right - 1]);
    const center = {
      latitude: start.latitude + (end.latitude - start.latitude) * fraction,
      longitude: start.longitude + (end.longitude - start.longitude) * fraction,
    };
    if (!samples.some((previous) => distanceBetween(previous, center) < 850)) {
      samples.push(center);
    }
  }
  return samples;
}

function formatFare(route) {
  const text = route.localizedValues?.transitFare?.text;
  if (text) return text;
  const fare = route.travelAdvisory?.transitFare;
  if (!fare?.currencyCode) return null;
  const units = Number(fare.units ?? 0);
  const nanos = Number(fare.nanos ?? 0);
  const value = units + nanos / 1e9;
  return Number.isFinite(value)
    ? new Intl.NumberFormat('en-US', { style: 'currency', currency: fare.currencyCode }).format(value)
    : null;
}

const busVehicleTypes = new Set(['BUS', 'INTERCITY_BUS', 'TROLLEYBUS', 'SHARE_TAXI']);
const minutesBetween = (start, end) => Math.ceil(Math.max(0, end - start) / minute);

export function parseRoute(route, departure) {
  if (!route) return null;
  const totalSeconds = seconds(route.duration);
  if (totalSeconds == null) return null;
  const steps = (route.legs ?? []).flatMap((leg) => leg.steps ?? []);
  const legs = [];
  let cursor = departure;
  for (const step of steps) {
    const durationSeconds = seconds(step.staticDuration);
    const polyline = decodePolyline(step.polyline?.encodedPolyline);
    const path = polyline.length ? polyline
      : [step.startLocation?.latLng, step.endLocation?.latLng].filter(isPoint);
    if (step.travelMode === 'WALK') {
      if (durationSeconds == null) return null;
      const end = cursor + durationSeconds * 1000;
      const previous = legs.at(-1);
      if (previous?.kind === 'walk') {
        previous.arrival = end;
        previous.minutes = minutesBetween(previous.departure, end);
        previous.path.push(...path);
      } else if (durationSeconds > 0) {
        legs.push({ kind: 'walk', minutes: minutesBetween(cursor, end), departure: cursor, arrival: end, path });
      }
      cursor = end;
      continue;
    }
    if (step.travelMode !== 'TRANSIT') return null;
    const details = step.transitDetails;
    const board = Date.parse(details?.stopDetails?.departureTime);
    const exit = Date.parse(details?.stopDetails?.arrivalTime);
    if (!Number.isFinite(board) || !Number.isFinite(exit) ||
        exit < board || cursor - board > 45_000 || board < departure) {
      return null;
    }
    const line = details.transitLine;
    const isBus = busVehicleTypes.has(line?.vehicle?.type);
    const mode = isBus ? 'Bus' : line?.vehicle?.name?.text || 'Transit';
    const lineName = line?.nameShort || line?.name;
    const agencies = (line?.agencies ?? []).filter(({ name }) => typeof name === 'string' && name);
    legs.push({
      kind: isBus ? 'bus' : 'transit',
      minutes: minutesBetween(board, exit),
      departure: board,
      arrival: exit,
      service: lineName ? `${mode} ${lineName}` : mode,
      boardStop: details.stopDetails.departureStop?.name,
      exitStop: details.stopDetails.arrivalStop?.name,
      agency: agencies.map(({ name }) => name).join(', ') || null,
      agencyUrl: agencies.length === 1 ? secureWebsite(agencies[0].uri) : null,
      path,
    });
    cursor = exit;
  }
  if (!legs.length) return null;
  const transitLegs = legs.filter((leg) => leg.kind !== 'walk');
  const fare = transitLegs.length ? formatFare(route) : null;
  if (fare != null && transitLegs.length === 1) transitLegs[0].fare = fare;
  const routePath = decodePolyline(route.polyline?.encodedPolyline);
  return {
    legs, fare,
    arrival: transitLegs.length ? cursor : departure + totalSeconds * 1000,
    routePath: routePath.length ? routePath : legs.flatMap((leg) => leg.path),
    walkingMinutes: legs.reduce((total, leg) => total + (leg.kind === 'walk' ? leg.minutes : 0), 0),
  };
}

function localClock(timestamp, place) {
  const zone = place.timeZone?.id;
  if (zone) {
    try {
      const components = new Intl.DateTimeFormat('en-US', {
        timeZone: zone, year: 'numeric', month: 'numeric', day: 'numeric',
        hour: 'numeric', minute: 'numeric', hourCycle: 'h23',
      }).formatToParts(timestamp);
      const byName = Object.fromEntries(components.map(({ type, value }) => [type, Number(value)]));
      return Date.UTC(byName.year, byName.month - 1, byName.day, byName.hour, byName.minute);
    } catch (error) {
      if (!(error instanceof RangeError)) throw error;
    }
  }
  return Number.isInteger(place.utcOffsetMinutes)
    ? Math.floor(timestamp / minute) * minute + place.utcOffsetMinutes * minute
    : null;
}

function openingPoint(point) {
  const { year, month, day: date } = point?.date ?? {};
  return year && month && date
    ? Date.UTC(year, month - 1, date, point.hour ?? 0, point.minute ?? 0)
    : null;
}

function weeklyPoint(point) {
  return ((point.day ?? 0) * 24 * 60 + (point.hour ?? 0) * 60 + (point.minute ?? 0)) * minute;
}

export function openForMeal(place, arrival, mealMinutes, now) {
  const start = localClock(arrival, place);
  const end = localClock(arrival + mealMinutes * minute, place);
  const today = localClock(now, place);
  if (start == null || end == null || today == null) return null;
  const todayStart = Math.floor(today / day) * day;
  const current = place.currentOpeningHours?.periods;
  if (Array.isArray(current) && start >= todayStart && end <= todayStart + 7 * day) {
    if (!current.length) return false;
    let dated = false;
    for (const period of current) {
      const open = openingPoint(period.open);
      const close = openingPoint(period.close);
      if (open == null || (period.close && close == null)) continue;
      dated = true;
      if (start >= open && end <= (close ?? todayStart + 7 * day) && start < end) return true;
    }
    if (dated) return false;
  }
  const regular = place.regularOpeningHours?.periods;
  if (!Array.isArray(regular)) return null;
  const sunday = Math.floor(start / day) * day - new Date(start).getUTCDay() * day;
  for (const period of regular) {
    if (!period.open) continue;
    const open = sunday + weeklyPoint(period.open);
    if (!period.close) return true;
    let close = sunday + weeklyPoint(period.close);
    if (close <= open) close += 7 * day;
    for (const shift of [0, -7 * day]) {
      if (start >= open + shift && end <= close + shift && start < end) return true;
    }
  }
  return false;
}

function usd(money) {
  if (!money || money.currencyCode !== 'USD') return null;
  const amount = Number(money.units ?? 0) + Number(money.nanos ?? 0) / 1e9;
  return Number.isFinite(amount) && amount >= 0 ? amount : null;
}

function secureWebsite(value) {
  if (typeof value !== 'string') return null;
  try {
    const url = new URL(value);
    return (url.protocol === 'https:' || url.protocol === 'http:') && !url.username && !url.password
      ? url.toString() : null;
  } catch {
    return null;
  }
}

function googleMapsPlaceUrl(place) {
  const listing = secureWebsite(place.googleMapsUri);
  if (listing?.startsWith('https://')) return listing;

  // A Place ID identifies the exact venue when the listing URI is absent.
  const url = new URL('https://www.google.com/maps/search/');
  url.searchParams.set('api', '1');
  url.searchParams.set('query', place.formattedAddress || place.displayName.text);
  url.searchParams.set('query_place_id', place.id);
  return url.toString();
}

function priceRangeText(place) {
  const lower = usd(place.priceRange?.startPrice);
  const upper = usd(place.priceRange?.endPrice);
  if (lower == null || upper == null) return null;
  const format = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 2 });
  return `${format.format(lower)}–${format.format(upper)} listed price range`;
}

function qualifiesAsCandidate(place, filters, excluded) {
  if (!place.id || !place.displayName?.text || excluded.includes(place.id)) return false;
  if (place.businessStatus && place.businessStatus !== 'OPERATIONAL') return false;
  if (typeof place.rating === 'number' && place.rating < filters.minRating) return false;
  const lower = usd(place.priceRange?.startPrice);
  if (lower != null && lower > filters.maxPrice) return false;
  const diet = filters.diet.trim().toLowerCase();
  if (diet === 'vegan') return place.types?.includes(veganRestaurantType) === true;
  return diet !== 'vegetarian' || place.servesVegetarianFood !== false;
}

function assemblePlan(request, plan, restaurant, options = {}) {
  const { arrival, legs, fare } = plan;
  return {
    id: restaurant?.id ?? 'live-normal',
    restaurant,
    legs,
    arrival,
    addedMinutes: options.addedMinutes ?? 0,
    origin: request.origin,
    destination: request.destination,
    deadline: request.deadline,
    mealMinutes: restaurant ? request.filters.mealMinutes : 0,
    mealStopAfterLeg: options.mealStopAfterLeg,
    mealArrival: options.mealArrival,
    journeyFare: fare,
    note: options.note ?? 'Transit and walking estimates from Google Maps.',
  };
}

const placeWaypoint = (placeId) => ({ placeId });
const addressWaypoint = (address) => ({ address });

export class GoogleTripPlanner {
  constructor({ key, fetcher = fetch }) {
    if (!key) throw new Error('GOOGLE_MAPS_API_KEY is required.');
    this.key = key;
    this.fetcher = fetcher;
  }

  async request(url, fields, body) {
    const response = await this.fetcher(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': this.key,
        'X-Goog-FieldMask': fields,
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(9_000),
    });
    if (!response.ok) {
      throw new RequestError('Google Maps could not return live trip data. Try again in a moment.', 502);
    }
    return response.json();
  }

  async route(origin, destination, departure) {
    const data = await this.request(routesEndpoint, routeFields, {
      origin, destination, travelMode: 'TRANSIT',
      departureTime: new Date(departure).toISOString(),
      transitPreferences: { routingPreference: 'LESS_WALKING' },
      languageCode: 'en-US',
    });
    return parseRoute(data.routes?.[0], departure);
  }

  async nearby(center, type) {
    const data = await this.request(placesEndpoint, placeFields, {
      includedTypes: [type],
      maxResultCount: 5,
      rankPreference: 'POPULARITY',
      languageCode: 'en',
      locationRestriction: { circle: { center, radius: 1150 } },
    });
    return data.places ?? [];
  }

  async stop(request, restaurant, normal, origin, destination) {
    const { filters, departure, deadline, now } = request;
    const location = placeWaypoint(restaurant.id);
    const outbound = await this.route(origin, location, departure);
    if (!outbound || outbound.walkingMinutes > filters.maxWalk) return null;
    const afterMeal = outbound.arrival + filters.mealMinutes * minute;
    if (afterMeal >= deadline) return null;
    const open = openForMeal(restaurant, outbound.arrival, filters.mealMinutes, now);
    if (open === false) return null;
    const onward = await this.route(location, destination, afterMeal);
    if (!onward || onward.arrival > deadline ||
        outbound.walkingMinutes + onward.walkingMinutes > filters.maxWalk) return null;
    const addedMinutes = Math.ceil((onward.arrival - normal.arrival - filters.mealMinutes * minute) / minute);
    if (addedMinutes > filters.maxAdded) return null;
    const diet = filters.diet.trim().toLowerCase();
    const evidence = diet === 'vegan'
      ? 'Google Maps lists this as a vegan restaurant. Ask the restaurant about the dish and preparation.'
      : diet === 'vegetarian' && restaurant.servesVegetarianFood === true
        ? 'Google Maps lists vegetarian food. Ask the restaurant which dish meets your needs.'
        : 'Ask the restaurant about the menu and preparation.';
    const types = restaurant.types ?? [];
    const amenity = types.includes('cafe') || types.includes('coffee_shop')
      ? 'cafe'
      : types.includes('fast_food_restaurant') ? 'fast_food' : 'restaurant';
    const attributions = (restaurant.attributions ?? [])
      .filter(({ provider }) => typeof provider === 'string' && provider.trim())
      .map(({ provider, providerUri }) => ({ provider: provider.trim(), url: secureWebsite(providerUri) }));
    const meal = {
      id: restaurant.id,
      name: restaurant.displayName.text,
      dish: 'Check the menu',
      description: [
        priceRangeText(restaurant) ?? 'Check meal price',
        open === true ? 'Listed open for the meal window' : 'Check opening hours',
        ...attributions.map(({ provider }) => provider),
      ].join(' · '),
      evidence,
      amenity,
      price: null,
      rating: restaurant.rating ?? null,
      menuUrl: secureWebsite(restaurant.websiteUri),
      googleMapsUrl: googleMapsPlaceUrl(restaurant),
      googlePlaceId: restaurant.id,
      attributions,
      address: restaurant.formattedAddress,
    };
    const fare = [
      outbound.fare && `${outbound.fare} to meal`,
      onward.fare && `${onward.fare} onward`,
    ].filter(Boolean).join(' · ') || null;
    return assemblePlan(request, {
      arrival: onward.arrival, legs: [...outbound.legs, ...onward.legs], fare,
    }, meal, {
      addedMinutes,
      mealStopAfterLeg: outbound.legs.length,
      mealArrival: outbound.arrival,
      note: 'Confirm the dish, price, and opening hours. Fare estimates are quoted separately by Google Maps.',
    });
  }

  async plan(request) {
    const origin = addressWaypoint(request.origin);
    const destination = addressWaypoint(request.destination);
    const normal = await this.route(origin, destination, request.departure);
    if (!normal) return { normal: null, candidates: [] };
    const normalPlan = assemblePlan(request, normal, null);
    if (!request.filters || request.departure >= request.deadline) {
      return { normal: normalPlan, candidates: [] };
    }
    const areas = sampleRoute(normal.routePath);
    const { filters } = request;
    const diet = filters.diet.trim().toLowerCase();
    const placeType = diet === 'vegan' ? veganRestaurantType : 'restaurant';
    const placesByArea = await Promise.all(areas.map((area) => this.nearby(area, placeType)));
    const allPlaces = [...new Map(placesByArea.flat().map((place) => [place.id, place])).values()];
    const vegetarian = diet === 'vegetarian';
    const candidates = allPlaces
      .filter((place) => qualifiesAsCandidate(place, filters, request.excludedPlaceIds))
      .sort((a, b) => (vegetarian ? Number(b.servesVegetarianFood === true) -
        Number(a.servesVegetarianFood === true) : 0) || (b.rating ?? 0) - (a.rating ?? 0));
    const settled = await Promise.allSettled(candidates.slice(0, 6).map(
      (place) => this.stop(request, place, normal, origin, destination),
    ));
    const results = settled.filter((entry) => entry.status === 'fulfilled' && entry.value != null);
    if (!results.length) {
      const failure = settled.find((entry) => entry.status === 'rejected');
      if (failure) throw failure.reason;
    }
    return {
      normal: normalPlan,
      candidates: results.map((entry) => entry.value)
        .sort((a, b) => a.addedMinutes - b.addedMinutes || a.arrival - b.arrival),
    };
  }
}
