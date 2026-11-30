# Human_app

Eat Mode helps older adults choose a lunch stop on a transit trip. The app implements the revised interface in Figure 1 of the Part 3 evaluation plan on Android and iOS.

## Try the Part 3 flow

1. Start on **Normal route**, with Sea-Tac as the origin and Shoreline as the destination.
2. Tap **Eat Mode**. Tap a numbered map pin or restaurant card, open the menu, or compare stops. The default is Taste of Xi’an.
3. Tap **Preview trip**. Red arrows tie each duration to its leg. The detailed map shows yellow buses, dotted teal walking, transfer markers and the fare beside each bus number.
4. Tap **Start**. The confirmation lists the next transit service, stop names, the service after lunch and final arrival. **Normal route** restores the direct trip.
5. Open **Filters** to edit dietary, cost, rating, detour and walking limits. Set the budget to **$15** for the no-match exercise. From confirmation, use **Simulate a disruption** to try a restaurant closure or a missed connection. The app keeps the current filters during replanning.

This scenario uses the report's simulated times, fares, stop names and menu evidence. It is available offline and is intended for the study. The photos are illustrative dishes and the app fee is zero.

## Run locally

Use Flutter **3.38.4** and Dart **3.10.3**, an Android SDK for Android, or macOS with Xcode and an iOS Simulator for iOS.

```sh
flutter pub get
flutter devices
flutter run -d YOUR_DEVICE_ID
```

| Target | Build |
| --- | --- |
| Android installable test APK | `flutter build apk --release` |
| iPhone Simulator on a Mac | `flutter build ios --simulator --debug` |
| Physical iPhone | Open `ios/Runner.xcworkspace`, choose a signing team in Xcode and run on the device. Use `flutter build ipa` with distribution signing for TestFlight. |

The Android APK is signed with a development key for direct installation. For a store release, configure a distribution key. GitHub Actions creates Android and iOS Simulator artifacts. To run the archived simulator app, start an iPhone simulator and run `xcrun simctl install booted Runner.app` and `xcrun simctl launch booted app.humanstudy.humanApp`.

## Live planning

The default build runs the study scenario. Set up the optional [live data service](server/README.md) for real transit and restaurant searches. The live interface uses the same planning flow, shows a sequential itinerary and opens Google Maps for navigation. The service needs a server-side Google Maps Platform key with Routes and Places enabled. The app asks users to confirm restaurant hours, dish and price with the venue. Google Maps may return a fare for a whole trip, which is shown at that scope.

## Research tools

From **Normal route**, open **Research tools** for between-subjects planning, counterbalanced within-subjects recovery, moderated lunch and beta diary. The tools support timing, moderator scoring, large-type surveys and opt-in local JSON export. Research records stay on the phone until copied by the moderator. Use study slots in place of names.

## Project layout

| Path | Purpose |
| --- | --- |
| `lib/app/` | Shared theme |
| `lib/domain/` | Trip, restaurant and filter types |
| `lib/data/` | Offline study data and the live service client |
| `lib/features/planner/` | User screens, route drawings, filters and navigation |
| `lib/features/study/` | Study assignments, timers, surveys and local records |
| `assets/images/` | Original Part 3 dish artwork |
| `android/`, `ios/` | Native project and host settings |
| `server/` | Optional live route and restaurant endpoint |
| `test/`, `.github/workflows/` | Behavioral checks and mobile packaging |

```sh
flutter analyze
flutter test
node --test server/route-planner.test.mjs
```

The India Taste image uses [Chole Bhature from Nagpur](https://commons.wikimedia.org/wiki/File:Chole_Bhature_from_Nagpur.JPG) by Dheerajk88 under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The Taste of Xi’an photo comes from the project’s Part 3 prototype.
