# Arc Family

An alternative entry point for Arc Launcher with one row of three Android TV apps.
It uses Arc's native application banners, launch and system settings channel, and
boundary-aligned clock service. Only the clock repaints each second. The regular Play and GitHub flavors retain their
normal interface. This flavor does not initialize Watch Next, the updater,
network-usage reporting, video wallpapers or online recommendations.

## Build

Use the pinned Flutter SDK in `.fvmrc`, Android SDK 36 and JDK 17. Configure release
signing locally using the existing Android signing configuration. Never publish
your keystore or local properties.

```sh
flutter pub get
flutter test test/family_test.dart
flutter build apk --release --flavor family --target lib/family.dart
```

The package is `com.omeda.arc.family`. Run the family flavor with the specified
entry point. Select the system gear with Up, return to the dock with Down,
and move between apps with Left and Right. Back returns focus to the first tile.

## Appearance

Press Up in the dock, Right from the gear and OK to temporarily invert
the current appearance. Press OK again to resume Auto immediately. Down
returns to the previous app. The override expires at the next Bangkok
sunrise or sunset, including when the launcher is reopened later.
Light uses a silver-to-blue-gray
gradient and Dark uses charcoal. Both keep a pure black clock surround.
Changing the appearance leaves the actual time and weather icon alone.

## Data and credits

The Sunday-first
calendar dims weekends and circles today. The clock includes the 24-hour time.
The weather panel uses Bangkok-local daily high and low temperatures in °C
and hides the previous day’s range after midnight.

The rounded typeface is [Nunito](https://github.com/googlefonts/nunito),
bundled with its [SIL Open Font License](fonts/OFL.txt).

Weather and sunrise times come from [Open-Meteo](https://open-meteo.com/).
[Air quality estimates](https://open-meteo.com/en/docs/air-quality-api)
are from CAMS via Open-Meteo. US AQI and PM2.5 are model estimates, not
a sensor at the market. Requests use fixed Chatuchak district coordinates
and no device location. The provider sees the connection IP. The app keeps
recent responses locally, hides stale readings and uses 06:00–18:00
Bangkok time as the offline daylight fallback.
