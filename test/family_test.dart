import 'package:arclauncher/family.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  test('override ends exactly at the next local sunrise or sunset', () {
    final info = Conditions();
    info.data['weather'] = {
      'daily': {
        'sunrise': ['2026-12-31T06:37', '2027-01-01T06:38'],
        'sunset': ['2026-12-31T18:03', '2027-01-01T18:04'],
      },
    };
    for (final (now, end, mode) in [
      (DateTime.utc(2026, 12, 31, 5), DateTime.utc(2026, 12, 31, 6, 37), Appearance.light),
      (DateTime.utc(2026, 12, 31, 12), DateTime.utc(2026, 12, 31, 18, 3), Appearance.dark),
      (DateTime.utc(2026, 12, 31, 23), DateTime.utc(2027, 1, 1, 6, 38), Appearance.light),
    ]) {
      expect(info.nextSwitch(now), end);
      expect(Appearance.current(now, null, info.day(now)), Appearance.auto);
      expect(Appearance.current(now, end, info.day(now)), mode);
      expect(Appearance.current(end, end, info.day(end)), Appearance.auto);
    }
    expect(Conditions().nextSwitch(DateTime.utc(2026, 12, 31, 23)), DateTime.utc(2027, 1, 1, 6));
  });
  test('Bangkok day rolls over at 17:00 UTC and uses local sunrise', () {
    final now = bangkok(DateTime.utc(2026, 12, 31, 17));
    expect(now, DateTime.utc(2027, 1, 1));
    final info = Conditions();
    info.data['weather'] = {
      'daily': {
        'sunrise': ['2027-01-01T06:37'],
        'sunset': ['2027-01-01T18:03'],
      },
    };
    expect(info.day(now.add(const Duration(hours: 6, minutes: 36))), isFalse);
    expect(info.day(now.add(const Duration(hours: 6, minutes: 37))), isTrue);
    expect(info.day(now.add(const Duration(hours: 18, minutes: 3))), isFalse);
  });

  test('expired and future air estimates are hidden', () {
    final info = Conditions();
    info.data['air'] = {
      'current': {'time': '2026-12-17T02:00', 'us_aqi': 98},
    };
    expect(info.current('air', DateTime.utc(2026, 12, 17, 1)), isNull);
    expect(info.current('air', DateTime.utc(2026, 12, 17, 3))?['us_aqi'], 98);
    expect(info.current('air', DateTime.utc(2026, 12, 17, 4)), isNull);
  });

  testWidgets('daily range follows Bangkok dates and keeps air readings visible', (tester) async {
    final info = Conditions();
    final now = bangkok(DateTime.utc(2026, 12, 16, 19));
    info.data['weather'] = {
      'current': {'time': '2026-12-17T02:00', 'temperature_2m': 27.8, 'weather_code': 2},
      'daily': {
        'time': ['2026-12-17'],
        'temperature_2m_max': [33.9],
        'temperature_2m_min': [26.3],
      },
    };
    info.data['air'] = {
      'current': {'time': '2026-12-17T02:00', 'us_aqi': 98, 'pm2_5': 22.9},
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: SizedBox.square(dimension: 396, child: conditions(info, now))),
      ),
    );
    for (final label in ['28°', 'Partly Cloudy', 'H:34° L:26°', 'AQI 98', 'PM2.5  22.9 µg/m³']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(info.extreme('temperature_2m_max', bangkok(DateTime.utc(2026, 12, 17, 17))), isNull);
    expect(info.extreme('missing', now), isNull);
  });

  testWidgets('six-week calendar includes the last Sunday and highlights today', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: SizedBox.square(dimension: 396, child: calendar(DateTime.utc(2026, 5, 31), false))),
      ),
    );
    expect(find.text('MAY'), findsOneWidget);
    for (int i = 1; i <= 31; i++) {
      expect(find.text('$i'), findsOneWidget);
    }
    final selected = tester.widget<Container>(
      find.ancestor(of: find.text('31'), matching: find.byType(Container)).first,
    );
    expect((selected.decoration as BoxDecoration).color, const Color(0xffff4149));
  });

  testWidgets('three tile order, gear and remote controls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const bridge = MethodChannel('me.efesser.flauncher/method');
    final actions = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (call) async {
      if (call.method == 'getApplicationBanner') return Uint8List(0);
      actions.add(call.method == 'launchApp' ? call.arguments as String : call.method);
      return true;
    });
    await tester.pumpWidget(const MaterialApp(home: FamilyHome()));
    await tester.pumpAndSettle();
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    // Direction changes must not replace the image subtree, even for one frame.
    final banners = find.byType(FutureBuilder<Uint8List>);
    final mounted = banners.evaluate().toList();
    expect(mounted, hasLength(3));
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(banners.evaluate().toList(), orderedEquals(mounted));
    }
    for (final app in apps.values) {
      expect(find.text(app), findsOneWidget);
      await press(LogicalKeyboardKey.select);
      await press(LogicalKeyboardKey.arrowRight);
    }
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.select);
    expect(actions, [...apps.keys, 'openSettings']);
    await press(LogicalKeyboardKey.arrowRight);
    expect(find.text('Auto'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    await press(LogicalKeyboardKey.select);
    expect(find.text('Auto'), findsNothing);
    expect(prefs.getString('overrideUntil'), isNotNull);
    await press(LogicalKeyboardKey.select);
    expect(find.text('Auto'), findsOneWidget);
    expect(prefs.getString('overrideUntil'), isNull);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    expect(actions.last, apps.keys.last);
    await tester.pumpWidget(const SizedBox());
  });
}
