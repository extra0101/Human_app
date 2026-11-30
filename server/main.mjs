import { createLiveService } from './live-service.mjs';
import { GooglePlacePhotos } from './place-photos.mjs';
import { GoogleTripPlanner } from './route-planner.mjs';

const port = Number(process.env.PORT || 8787);
const host = process.env.HOST || '127.0.0.1';
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('Set PORT to a valid listen port.');
}

const routesKey = process.env.GOOGLE_MAPS_API_KEY;
const photosEnabled = process.env.HUMAN_ENABLE_GOOGLE_PHOTOS === '1';
if (!routesKey && !photosEnabled) {
  throw new Error('Set GOOGLE_MAPS_API_KEY for trip searches or enable Google photos.');
}

const server = createLiveService({
  planner: routesKey ? new GoogleTripPlanner({ key: routesKey }) : null,
  photoService: photosEnabled ? new GooglePlacePhotos({
    key: process.env.GOOGLE_PLACES_PHOTOS_API_KEY || routesKey,
  }) : null,
  token: process.env.HUMAN_LIVE_ACCESS_TOKEN,
  allowedOrigin: process.env.HUMAN_LIVE_WEB_ORIGIN,
  requestLimit: Number(process.env.HUMAN_LIVE_REQUESTS_PER_MINUTE || 20),
});
server.listen(port, host, () => console.log(`Human_app live service listening on ${host}:${port}`));
