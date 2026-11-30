# Human_app

Eat Mode is a transit trip planner for the web, Android, and iOS. It finds meal stops that fit a Seattle-area trip and also includes the Part 3 research scenario.

## Plan a real trip

1. Open **Plan a trip**. Enter a street address, station, landmark or local restaurant for each end of the trip. Try **UW Stadium** to **UW Mechanical Building**. The form also accepts `400 Broad St` and `UD` for University District. Times are shown in Pacific Time.
2. Review the direct route. Use **Edit trip** to update the route, timing or meal options. Tap **Find meal stops** to compare restaurants near the route. Tap a criterion on the meal-stop screen to edit it directly, or open **Filters** to edit all criteria.
3. Pick a restaurant and preview the rides, walking segments, transfers and arrival. Confirm any missing menu, price or opening-hour details with the venue. You can open its listing in Google Maps.
4. Start the trip and open directions to the restaurant or onward to the destination. If you miss a connection or a restaurant closes, tap **Replan a disruption** and choose your current stop. The planner carries your meal filters forward.

The Seattle map draws actual streets, paths and parks from OpenStreetMap. Yellow follows the published bus shapes, blue shows other transit, and teal dots follow mapped walking paths. The map shows each ride's departure, duration and published adult single-ride fare where available. Stops mark the actual boarding and exit points. Walking times use a 4 km/h pace. Confirm current service and transfer credits with the agency, and menus and prices with the venue. The [data folder](assets/service/README.md) gives coverage, attribution and refresh commands. **Open a trip in Google Maps** computes directions when it opens and works wherever Google Maps offers transit.

## Google Maps Platform

The optional server connects to Google Routes and Places. A configured build offers **Plan with Google Maps data** for in-app transit and restaurant results. The key stays on the server. See the [service setup](server/README.md) for the Maps Demo Key where eligible, production credentials, and the request/response contract. Transit links to Google Maps work with any build.

Restaurant cards show a bundled venue photo, cuisine example or venue-category example, in that order. Each example is labeled and links to its photo credit. Tap the card's photo area to open the restaurant's Google Maps listing. With a configured [Place Photos service](server/README.md#enable-dish-photos), you can browse available pictures and select one with its photographer credit.

## Part 3 example

Choose **Part 3 example** for the original Sea-Tac to Shoreline scenario. The two restaurant photos, numbered pins, red duration arrows, yellow bus lines, dotted teal walking, transfer markers, and fares follow the final Figure 1. Set the budget to $15 to test the no-match flow. **Research tools** provides the controlled study, moderated lunch and beta diary flows with timing, large-type surveys, and opt-in local JSON export.

## Run or build

Use Flutter 3.38.4 and Dart 3.10.3. Run the web app in Chrome or use `-d edge` on Windows.

```sh
flutter pub get
flutter run -d chrome
```

For a web release, build and serve the entire `build/web/` directory over HTTP. For example, run the following from the repository root and open `http://127.0.0.1:8788/` in your browser.

```sh
flutter build web --release --no-web-resources-cdn --pwa-strategy=none
node tools/prepare_web_fonts.mjs
python -m http.server 8788 --bind 127.0.0.1 --directory build/web
```

The font preparation step uses the bundled WOFF2 versions of Roboto in the web release. Android and iOS builds use the TrueType originals.

To host under a subpath, add `--base-href /your-subpath/` to the build. The web release can use bundled Seattle route data and the Part 3 example with no API credentials. Research records stay in storage for the browser profile and site origin that collected them.

For native development, install the Android SDK or use a Mac with Xcode for iOS.

```sh
flutter pub get
flutter devices
flutter run -d YOUR_DEVICE_ID
```

| Target | Build |
| --- | --- |
| Android installable test APK | `flutter build apk --release` |
| iPhone Simulator | `flutter build ios --simulator --debug` |
| Physical iPhone | Open `ios/Runner.xcworkspace` and select a signing team. Use `flutter build ipa` for signed distribution. |

GitHub Actions packages `Human_app-web`, `Human_app-android`, and `Human_app-ios-simulator`. Extract the web artifact to a directory and serve it over HTTP as above. The test APK uses a development signing key. To use the iOS archive, unpack it on a Mac, boot an iPhone Simulator, then run `xcrun simctl install booted Runner.app` and `xcrun simctl launch booted app.humanstudy.humanApp`.

## Project layout

| Path | Purpose |
| --- | --- |
| `lib/domain/` | Trips, places and dining criteria |
| `lib/data/seattle/` | Offline timetables, stop search and meal routing |
| `lib/data/live/`, `server/` | Optional Google Routes and Places integration |
| `lib/features/planner/` | Trip entry, shortlist, preview, confirmation |
| `lib/features/study/` | Study assignments, timers, surveys and local records |
| `assets/service/`, `tools/` | Source notices, bundled data and refresh tools |
| `android/`, `ios/`, `web/` | Platform projects |
| `test/`, `.github/workflows/` | Tests and release packaging |

```sh
flutter analyze
flutter test
node --test server/route-planner.test.mjs
```

The India Taste example uses [Chole Bhature from Nagpur](https://commons.wikimedia.org/wiki/File:Chole_Bhature_from_Nagpur.JPG) by Dheerajk88 under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The Taste of Xi’an photo comes from the Part 3 prototype.
