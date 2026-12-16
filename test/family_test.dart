import 'package:arclauncher/family.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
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
    await tester.pumpWidget(const SizedBox());
  });
}
