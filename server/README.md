# Live transit service

Human_app uses its bundled Seattle scenario by default. A separately configured Android or iOS build can also request current transit plans and restaurant candidates. The app sends the two places, travel times, and meal limits to this service when the user runs a live search. The service does not write requests or Google Maps results to disk.

## Run the service

1. In Google Cloud, enable billing, **Routes API**, and **Places API (New)**. Create a server-side key with API restrictions for those two services and an IP restriction for your server. Keep the key in the host's secret store.
2. Set the following environment variables on a host with Node.js 22 or newer. Generate a random access token for your study cohort, and enter the same token in the study builds.

   | Environment variable | Value |
   | --- | --- |
   | `GOOGLE_MAPS_API_KEY` | Server-side Google Maps Platform key |
   | `HUMAN_LIVE_ACCESS_TOKEN` | Revocable cohort token of at least 16 bytes |
   | `HOST` | Listen address, defaults to `127.0.0.1` |
   | `PORT` | Listen port, defaults to `8787` |
   | `HUMAN_LIVE_REQUESTS_PER_MINUTE` | Shared plan request limit, defaults to `20` |

3. Run `node server/main.mjs` at the repository root. Verify the service is running with `GET /health`. Serve it through an HTTPS reverse proxy for physical phones.
4. Start or build Flutter with `--dart-define=HUMAN_LIVE_BASE_URL=https://your-host.example` and `--dart-define=HUMAN_LIVE_ACCESS_TOKEN=YOUR_COHORT_TOKEN`. Keep the Google Maps key on the server. Replace the cohort token if a build is shared outside the study. For public distribution, use per-user authentication and per-user quotas at the gateway.

The service makes up to 16 provider calls for a meal search: a direct transit route, up to three bounded nearby searches, and up to two transit queries for each of six restaurant candidates. Set provider quota and billing limits appropriate to your deployment.

## Interpret live results

- Nearby search samples the transit corridor. The planner requests separate transit itineraries to the restaurant and from the restaurant after the meal, then checks walking, added travel, and the arrival limit.
- A restaurant-level vegetarian flag or listed price range helps narrow the search. Confirm the actual dish, its price, preparation, and opening hours with the restaurant before leaving. Nearby Search lacks dish-level evidence and exact prices. The app presents restaurant suggestions as requiring menu confirmation.
- Transit times use the estimates in the Google Maps response and display in the study phone's local time. Fares are shown only where the provider returns a fare, and quotes for the two directions may differ from the amount charged after transfer discounts. For turn-by-turn navigation use the Google Maps handoff.
- Live results retain the Google Maps attribution and available transit agency information. Before deploying live results externally, publish the app's usage and privacy terms under your organization's Google Maps Platform agreement.

See [Transit routes](https://developers.google.com/maps/documentation/routes/transit-route), [Nearby Search](https://developers.google.com/maps/documentation/places/web-service/nearby-search), and [Google Maps Platform key security](https://developers.google.com/maps/api-security-best-practices).

Run the service tests with `node --test server/route-planner.test.mjs`. Tests use a mocked provider and require no key.
