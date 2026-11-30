import { createHmac, timingSafeEqual } from 'node:crypto';
import { distanceBetween, RequestError } from './route-planner.mjs';

const placesBase = 'https://places.googleapis.com/v1/';
const placeIdPattern = /^[A-Za-z0-9_-]{1,256}$/;
const photoNamePattern = /^places\/([A-Za-z0-9_-]{1,256})\/photos\/[A-Za-z0-9_-]{1,2048}$/;
const photoRefPattern = /^[A-Za-z0-9_-]{1,4096}\.[A-Za-z0-9_-]{43}$/;
const referenceDurationMs = 5 * 60_000;
const matchDistanceMeters = 150;

function textInput(value, maxLength) {
  if (typeof value !== 'string' || value.length > maxLength || /[\x00-\x1f\x7f]/.test(value)) return null;
  return value.trim() || null;
}

function validCoordinates(latitude, longitude) {
  return Number.isFinite(latitude) && Math.abs(latitude) <= 90 &&
    Number.isFinite(longitude) && Math.abs(longitude) <= 180;
}

export function readPhotoSearchInput(body) {
  const { placeId, name, address, latitude, longitude } = body;
  if (placeId != null) {
    if (typeof placeId !== 'string' || !placeIdPattern.test(placeId)) {
      throw new RequestError('Choose a valid Google Maps place.');
    }
    return { placeId };
  }
  const text = textInput(name, 160);
  const venueAddress = address == null ? null : textInput(address, 200);
  if (!text || (address != null && venueAddress == null) || !validCoordinates(latitude, longitude)) {
    throw new RequestError('Choose a restaurant that includes its location.');
  }
  return { name: text, address: venueAddress, point: { latitude, longitude } };
}

const unavailablePhoto = () => new RequestError('This photo link expired. Open the photos again.', 404);

export function readPhotoMediaInput(body) {
  if (typeof body.photoRef !== 'string' || !photoRefPattern.test(body.photoRef)) throw unavailablePhoto();
  return body.photoRef;
}

function normalizeName(name) {
  return typeof name === 'string'
    ? name.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
    : '';
}

function secureUrl(raw) {
  if (typeof raw !== 'string') return null;
  try {
    const uri = new URL(raw.startsWith('//') ? `https:${raw}` : raw);
    return uri.protocol === 'https:' && !uri.username && !uri.password && !uri.port ? uri : null;
  } catch {
    return null;
  }
}

function photoAttributions(photo) {
  return (photo.authorAttributions ?? []).flatMap((author) => {
    const displayName = author?.displayName;
    if (typeof displayName !== 'string' || !displayName.trim()) return [];
    const uri = secureUrl(author.uri)?.toString();
    return [{ displayName, ...(uri && { uri }) }];
  });
}

function mediaUrl(raw, key) {
  const url = secureUrl(raw);
  if (!url) return null;
  const googleMedia = ['googleusercontent.com', 'ggpht.com'].some((domain) =>
    url.hostname === domain || url.hostname.endsWith(`.${domain}`));
  if (!googleMedia || url.href.includes(key) ||
      [...url.searchParams.keys()].some((name) => /^(?:key|api_?key|x-goog-api-key)$/i.test(name))) return null;
  return url.href;
}

export class GooglePlacePhotos {
  constructor({ key, fetcher = fetch }) {
    if (typeof key !== 'string' || !key.trim()) {
      throw new Error('Set GOOGLE_PLACES_PHOTOS_API_KEY or GOOGLE_MAPS_API_KEY to enable Google photos.');
    }
    this.key = key;
    this.fetcher = fetcher;
    this.referenceKey = createHmac('sha256', key).update('Human_app Google Photos reference v1').digest();
  }

  async list(input, now = Date.now()) {
    const place = input.placeId
      ? await this.#request(`places/${input.placeId}`, { fields: 'id,photos' })
      : await this.#findPlace(input);
    if (!place || (input.placeId && place.id !== input.placeId)) return { photos: [] };
    const photos = (place.photos ?? []).flatMap((photo) => {
      if (photoNamePattern.exec(photo.name)?.[1] !== place.id ||
          !Number.isInteger(photo.widthPx) || photo.widthPx <= 0 ||
          !Number.isInteger(photo.heightPx) || photo.heightPx <= 0) return [];
      const payload = Buffer.from(JSON.stringify({ name: photo.name, expires: now + referenceDurationMs }))
        .toString('base64url');
      return [{
        photoRef: `${payload}.${this.#sign(payload)}`,
        widthPx: photo.widthPx,
        heightPx: photo.heightPx,
        attributions: photoAttributions(photo),
      }];
    }).slice(0, 10);
    return { photos };
  }

  async media(reference, now = Date.now()) {
    const [payload, signature] = reference.split('.');
    const expected = Buffer.from(this.#sign(payload));
    const provided = Buffer.from(signature);
    if (!timingSafeEqual(expected, provided)) throw unavailablePhoto();
    let resource;
    try {
      resource = JSON.parse(Buffer.from(payload, 'base64url').toString());
    } catch {
      throw unavailablePhoto();
    }
    if (typeof resource?.name !== 'string' || !photoNamePattern.test(resource.name) ||
        !Number.isSafeInteger(resource.expires) || resource.expires <= now) throw unavailablePhoto();
    const query = new URLSearchParams({ maxWidthPx: '720', maxHeightPx: '720', skipHttpRedirect: 'true' });
    const result = await this.#request(`${resource.name}/media?${query}`, { media: true });
    const uri = mediaUrl(result?.photoUri, this.key);
    if (!uri) throw new RequestError('Google Maps did not provide a usable photo link.', 502);
    return { uri };
  }

  async #findPlace({ name, address, point }) {
    const result = await this.#request('places:searchText', {
      fields: 'places.id,places.displayName,places.location,places.photos,places.businessStatus',
      body: {
        textQuery: address ? `${name}, ${address}` : name,
        pageSize: 5,
        locationBias: { circle: { center: point, radius: 350 } },
      },
    });
    const wanted = normalizeName(name);
    const matches = (result?.places ?? []).filter((place) => {
      const coordinates = place.location;
      return wanted && placeIdPattern.test(place.id ?? '') &&
        place.businessStatus !== 'CLOSED_PERMANENTLY' && normalizeName(place.displayName?.text) === wanted &&
        validCoordinates(coordinates?.latitude, coordinates?.longitude) &&
        distanceBetween(point, coordinates) <= matchDistanceMeters;
    });
    return matches.length === 1 ? matches[0] : null;
  }

  #sign(payload) {
    return createHmac('sha256', this.referenceKey).update(payload).digest('base64url');
  }

  async #request(path, { fields, body, media } = {}) {
    const response = await this.fetcher(placesBase + path, {
      method: body ? 'POST' : 'GET',
      headers: {
        'X-Goog-Api-Key': this.key,
        ...(fields && { 'X-Goog-FieldMask': fields }),
        ...(body && { 'Content-Type': 'application/json' }),
      },
      body: body ? JSON.stringify(body) : undefined,
      redirect: 'error',
      signal: AbortSignal.timeout(8_000),
    });
    if (media && (response.status === 400 || response.status === 404)) throw unavailablePhoto();
    if (response.status === 404) return null;
    if (response.status === 429) throw new RequestError('Google Maps photo search is busy. Try again in a minute.', 429);
    if (response.status === 401 || response.status === 403) {
      throw new RequestError('Google Maps photos are unavailable. Check the photo service configuration.', 503);
    }
    if (!response.ok) throw new RequestError('Google Maps photos are temporarily unavailable.', 502);
    return response.json();
  }
}
