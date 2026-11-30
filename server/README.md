# Google Maps trip service

Eat Mode can use this optional service to fetch transit routes and nearby restaurants. The app sends the chosen places, times, and meal limits to the service. The service holds requests and results in memory for the duration of each request. The app can also hand off directions and place searches to Google Maps using [Maps URLs](https://developers.google.com/maps/documentation/urls/get-started), which require no API key.

## Google Maps credentials

For a prototype, eligible personal Google accounts can use a [Maps Demo Key](https://developers.google.com/maps/demo-key) with Compute Routes and Places API (New). Google applies a daily quota and excludes user-generated photos and reviews from the demo key. For production, enable billing and the **Routes API** (`routes.googleapis.com`) and **Places API (New)** (`places.googleapis.com`). Restrict the production key to those APIs and the server's egress IP. Keep the Google key in the web service environment. [Google Maps Platform key security](https://developers.google.com/maps/api-security-best-practices)

## Run the service

1. Set the following environment variables on a host with Node.js 22 or newer. Generate a random access token for your test cohort and use the same token when building the app.

   | Environment variable | Value |
   | --- | --- |
   | `GOOGLE_MAPS_API_KEY` | Server-side Google Maps Platform key for trip planning |
   | `HUMAN_ENABLE_GOOGLE_PHOTOS` | Set to `1` to enable Google Maps photo selection |
   | `GOOGLE_PLACES_PHOTOS_API_KEY` | Server-side key for Places API (New) photos, with `GOOGLE_MAPS_API_KEY` as the fallback |
   | `HUMAN_LIVE_ACCESS_TOKEN` | Revocable cohort token of at least 16 bytes |
   | `HUMAN_LIVE_WEB_ORIGIN` | Exact web app origin for cross-origin requests, such as `https://eat.example` |
   | `HOST` | Listen address, defaults to `127.0.0.1` |
   | `PORT` | Listen port, defaults to `8787` |
   | `HUMAN_LIVE_REQUESTS_PER_MINUTE` | Shared plan and photo request limit, defaults to `20` |

2. At the repository root, run `node server/main.mjs`. Check `GET http://127.0.0.1:8787/health` for `{"status":"ok"}`. Use an HTTPS reverse proxy for deployments. The initial health check verifies the local service process. Use an authenticated route request to check the Google credentials.
3. Start or build Flutter with `--dart-define=HUMAN_LIVE_BASE_URL=https://your-host.example` and `--dart-define=HUMAN_LIVE_ACCESS_TOKEN=YOUR_COHORT_TOKEN`. The cohort token is readable from distributed mobile and browser builds. Use per-user authentication and per-user quotas at the gateway for public distribution.

A meal search makes at most 16 provider calls. It requests a direct route, up to three nearby searches, and up to two transit queries for each of six restaurant candidates. Monitor quotas and set billing alerts for your deployment.

### Enable dish photos

Enable Places API (New) on a Google Cloud project with billing. To serve photos without enabling the live trip planner, set `HUMAN_ENABLE_GOOGLE_PHOTOS=1` and `GOOGLE_PLACES_PHOTOS_API_KEY`. A deployment using the same billed key for routes and photos can set `HUMAN_ENABLE_GOOGLE_PHOTOS=1` and reuse `GOOGLE_MAPS_API_KEY`. The Maps Demo Key supports development of the other Places features and excludes user-contributed photos. [Place Photos documentation](https://developers.google.com/maps/documentation/places/web-service/place-photos) · [Maps Demo Key](https://developers.google.com/maps/demo-key)

The app requests candidates when the user opens a restaurant photo chooser. The location is matched using its Google Place ID or its name and nearby coordinates. The chooser shows the photographs with their supplied author attribution so the user can identify a representative dish. The service returns short-lived references and resolves them to Google media URLs on demand. The API key stays on the server. A photo reference lasts up to five minutes. Open the chooser again to refresh expired references. [Places attribution policy](https://developers.google.com/maps/documentation/places/web-service/policies)

For a photo-only deployment, build Flutter with `--dart-define=HUMAN_PHOTOS_BASE_URL=https://your-host.example` and `--dart-define=HUMAN_PHOTOS_ACCESS_TOKEN=YOUR_COHORT_TOKEN`. The Seattle planner can then show photos while it uses its bundled timetables. If no photo-specific settings are supplied, the app uses the configured live service. Tap **Photos** on a restaurant card, browse one photo at a time, and tap **Use this photo** to display it on that card for the current trip. A build without a configured photo service opens the listing in Google Maps.

### Send a route request

With the service running, use the cohort token from your host settings. This PowerShell example requests a trip during the next three hours.

```powershell
$departure = [DateTimeOffset]::UtcNow.AddMinutes(5)
$request = @{
  origin = 'Beacon Hill Station, Seattle, WA'
  destination = 'University of Washington Station, Seattle, WA'
  departure = $departure.ToString('o')
  deadline = $departure.AddHours(3).ToString('o')
  filters = @{ diet = 'Vegetarian'; maxPrice = 30; maxWalk = 25; maxAdded = 30; minRating = 4; mealMinutes = 30 }
}
Invoke-RestMethod 'http://127.0.0.1:8787/v1/plan' -Method Post -ContentType 'application/json' `
  -Headers @{ Authorization = "Bearer $env:HUMAN_LIVE_ACCESS_TOKEN" } -Body ($request | ConvertTo-Json -Depth 4)
```

## Interpret live results

- Nearby search samples the transit corridor. The planner requests separate transit itineraries to the restaurant and from the restaurant after the meal, then checks walking, added travel, and the arrival limit.
- A restaurant-level vegetarian flag or listed price range helps narrow the search. Confirm the actual dish, its price, preparation, and opening hours with the restaurant before leaving. Nearby Search lacks dish-level evidence and exact prices. The app presents restaurant suggestions as requiring menu confirmation.
- Transit times use the estimates in the Google Maps response and display in the study phone's local time. Fares are shown only where the provider returns a fare, and quotes for the two directions may differ from the amount charged after transfer discounts. For turn-by-turn navigation use the Google Maps handoff.
- Restaurant listings open directly in Google Maps for additional photos and reviews. The service returns the restaurant's own website separately when available. Online results retain provider attribution and available transit agency information. Before distributing a connected build, publish the app's online terms of use and privacy policy. Follow Google's [Places](https://developers.google.com/maps/documentation/places/web-service/policies) and [Routes](https://developers.google.com/maps/documentation/routes/policies) attribution requirements.

See [Transit routes](https://developers.google.com/maps/documentation/routes/transit-route), [Nearby Search](https://developers.google.com/maps/documentation/places/web-service/nearby-search), and [Google Maps Platform key security](https://developers.google.com/maps/api-security-best-practices).

Run `node --test server/route-planner.test.mjs` to exercise the actual HTTP service against a mocked Google provider. The tests require no key.
