# Arc Family

An alternative entry point for Arc Launcher with one row of three Android TV apps.
It uses Arc's native application banners, launch and system settings channel, and
minute-aligned clock service. The regular Play and GitHub flavors retain their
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

## Data and credits

The wallpaper is [Chatuchak Weekend Market Soi](https://commons.wikimedia.org/wiki/File:Chatuchak_Weekend_Market_Soi.jpg)
by [JJ Harrison](https://www.jjharrison.com.au/). The cropped, softened and
color-adjusted image in this fork is also licensed under
[CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/).

Weather and sunrise times come from [Open-Meteo](https://open-meteo.com/).
[Air quality estimates](https://open-meteo.com/en/docs/air-quality-api)
are from CAMS via Open-Meteo. US AQI and PM2.5 are model estimates, not
a sensor at the market. Requests use fixed Chatuchak district coordinates
and no device location. The provider sees the connection IP. The app keeps
recent responses locally, hides stale readings and uses 06:00–18:00
Bangkok time as the offline daylight fallback.
