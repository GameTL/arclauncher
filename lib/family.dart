// SPDX-License-Identifier: GPL-3.0-or-later
// Arc Launcher family layout for a three-button remote workflow.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flauncher_channel.dart';
import 'providers/clock_service.dart';

const apps = {
  'com.ais.mimo.aisplay.tv': 'AIS PLAY',
  'com.google.android.youtube.tv': 'YouTube',
  'com.netflix.ninja': 'Netflix',
};
const tick = Duration(seconds: 1);
DateTime bangkok(DateTime time) => time.toUtc().add(const Duration(hours: 7));

enum Appearance {
  auto('Auto', Icons.brightness_auto_rounded),
  light('Light', Icons.light_mode_rounded),
  dark('Dark', Icons.dark_mode_rounded);

  const Appearance(this.label, this.icon);
  final String label;
  final IconData icon;

  static Appearance current(DateTime now, DateTime? until, bool daylight) {
    if (until == null || !now.isBefore(until)) return auto;
    return daylight ? dark : light;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final until = DateTime.tryParse(prefs.getString('overrideUntil') ?? '');
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: FamilyHome(overrideUntil: until),
    ),
  );
}

class FamilyHome extends StatefulWidget {
  const FamilyHome({super.key, this.overrideUntil});
  final DateTime? overrideUntil;
  @override
  State<FamilyHome> createState() => _FamilyHomeState();
}

class _FamilyHomeState extends State<FamilyHome> with WidgetsBindingObserver {
  final channel = FLauncherChannel();
  final clock = ClockService();
  final gear = FocusNode();
  final modeButton = FocusNode();
  late DateTime? overrideUntil = widget.overrideUntil;
  final nodes = List.generate(apps.length, (_) => FocusNode());
  late final banners = apps.keys.map(channel.getApplicationBanner).toList();
  final weather = Conditions();
  int selected = 0;
  bool visible = false;
  int? lastMinute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FLauncherChannel.setHomePressedHandler(() => nodes.first.requestFocus());
    FLauncherChannel.setClockChangedHandler(clock.refresh);
    clock.addListener(refresh);
    resume();
  }

  void resume() {
    if (visible) return;
    visible = true;
    lastMinute = null;
    clock.subscribe(tick);
    clock.refresh();
  }

  void refresh() {
    if (!visible) return;
    final minute = clock.now.millisecondsSinceEpoch ~/ 60000;
    if (minute == lastMinute) return;
    lastMinute = minute;
    unawaited(
      weather.refresh(clock.now).then((changed) {
        if (mounted && changed) setState(() {});
      }),
    );
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resume();
    } else if (visible) {
      visible = false;
      clock.unsubscribe(tick);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FLauncherChannel.setClockChangedHandler(null);
    FLauncherChannel.setHomePressedHandler(null);
    clock.dispose();
    gear.dispose();
    modeButton.dispose();
    for (final node in nodes) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> cycleMode() async {
    final now = bangkok(clock.now);
    final next = overrideUntil?.isAfter(now) == true ? null : weather.nextSwitch(now);
    setState(() => overrideUntil = next);
    final prefs = await SharedPreferences.getInstance();
    if (next == null) {
      await prefs.remove('overrideUntil');
    } else {
      await prefs.setString('overrideUntil', next.toIso8601String());
    }
  }

  KeyEventResult handle(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      if (!modeButton.hasFocus) gear.requestFocus();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      nodes[selected].requestFocus();
    } else if ((gear.hasFocus || modeButton.hasFocus) &&
        (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight)) {
      (key == LogicalKeyboardKey.arrowLeft ? gear : modeButton).requestFocus();
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final delta = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
      nodes[(selected + delta).clamp(0, 2)].requestFocus();
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA) {
      if (event is KeyDownEvent) {
        if (gear.hasFocus) {
          channel.openSettings();
        } else if (modeButton.hasFocus) {
          unawaited(cycleMode());
        } else {
          channel.launchApp(apps.keys.elementAt(selected));
        }
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final now = bangkok(clock.now);
    final daylight = weather.day(now);
    final mode = Appearance.current(now, overrideUntil, daylight);
    final day = mode == Appearance.auto ? daylight : mode == Appearance.light;
    final idle = day ? Colors.black38 : Colors.white.withValues(alpha: .13);
    final modeInk = modeButton.hasFocus ? Colors.black : Colors.white;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) nodes.first.requestFocus();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          onKeyEvent: handle,
          child: Center(
            child: FittedBox(
              child: SizedBox(
                width: 1920,
                height: 1080,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: day
                                ? const [Color(0xffeceff1), Color(0xff92a5af)]
                                : const [Color(0xff313843), Color(0xff0b0e14)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 62,
                      top: 46,
                      child: Focus(
                        focusNode: gear,
                        onFocusChange: (_) => setState(() {}),
                        child: DecoratedBox(
                          decoration: BoxDecoration(shape: BoxShape.circle, color: gear.hasFocus ? Colors.white : idle),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Icon(
                              Icons.settings_outlined,
                              size: 48,
                              color: gear.hasFocus ? Colors.black : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 164,
                      top: 46,
                      child: Focus(
                        focusNode: modeButton,
                        onFocusChange: (_) => setState(() {}),
                        child: Semantics(
                          button: true,
                          label: 'Appearance',
                          value: mode.label,
                          child: GestureDetector(
                            onTap: cycleMode,
                            child: Container(
                              width: 190,
                              height: 84,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(42),
                                color: modeButton.hasFocus ? Colors.white : idle,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(mode.icon, size: 38, color: modeInk),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(mode.label, style: rounded(32, 750, color: modeInk)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 300,
                      top: 165,
                      child: Row(
                        children: [
                          panel(
                            calendar(now, day),
                            day
                                ? const [Color(0xffffffff), Color(0xfff7f8fb)]
                                : const [Color(0xff222222), Color(0xff0a0a0b)],
                          ),
                          const SizedBox(width: 60),
                          panel(CustomPaint(size: const Size.square(400), painter: Dial(clock)), const [
                            Colors.black,
                            Colors.black,
                          ]),
                          const SizedBox(width: 60),
                          panel(
                            conditions(weather, now),
                            day
                                ? const [Color(0xff266798), Color(0xff4784b8)]
                                : const [Color(0xff202236), Color(0xff394461)],
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 280,
                      top: 700,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(62),
                          color: day ? const Color(0x55ffffff) : const Color(0x20ffffff),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Row(
                            children: [
                              for (int i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 40), tile(i)],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget tile(int i) {
    final node = nodes[i];
    return Focus(
      focusNode: node,
      autofocus: i == 0,
      onFocusChange: (focused) {
        if (focused) selected = i;
      },
      child: ListenableBuilder(
        listenable: node,
        child: RepaintBoundary(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(25),
            child: FutureBuilder<Uint8List>(
              future: banners[i],
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                if (bytes != null && bytes.isNotEmpty) {
                  return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
                }
                return ColoredBox(
                  color: const Color(0xff15151a),
                  child: Center(child: Text(apps.values.elementAt(i), style: const TextStyle(fontSize: 44))),
                );
              },
            ),
          ),
        ),
        builder: (context, banner) => Transform.scale(
          scale: node.hasFocus ? 1.035 : 1,
          child: SizedBox(
            width: 400,
            height: 225,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Keep the banner first. Only the outline enters or leaves the tree.
                Positioned.fill(child: banner!),
                if (node.hasFocus)
                  Positioned.fill(
                    left: -11,
                    top: -11,
                    right: -11,
                    bottom: -11,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(36),
                        border: Border.all(color: Colors.white, width: 6),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle rounded(double size, int weight, {Color color = Colors.white, double spacing = 0}) => TextStyle(
  fontFamily: 'Nunito',
  fontSize: size,
  fontVariations: [ui.FontVariation.weight(weight.toDouble())],
  color: color,
  height: 1.0,
  letterSpacing: spacing,
);

Widget panel(Widget child, List<Color> colors) => RepaintBoundary(
  child: Container(
    width: 400,
    height: 400,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(76),
      border: Border.all(color: const Color(0x28ffffff), width: 2, strokeAlign: BorderSide.strokeAlignInside),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
    ),
    child: child,
  ),
);

Widget calendar(DateTime now, bool day) {
  const red = Color(0xffff4149);
  final ink = day ? const Color(0xff161618) : const Color(0xffdedee0);
  final weekend = day ? const Color(0xff68686c) : const Color(0xff96969a);
  final offset = DateTime.utc(now.year, now.month).weekday % 7;
  final last = DateTime.utc(now.year, now.month + 1, 0).day;
  final rows = math.max(5, (last + offset + 6) ~/ 7);
  Color columnColor(int column) => column == 0 || column == 6 ? weekend : ink;
  return Padding(
    padding: const EdgeInsets.fromLTRB(29, 50, 29, 33),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 13),
          child: Text(
            DateFormat('MMMM', 'en').format(now).toUpperCase(),
            style: rounded(25, 850, color: day ? const Color(0xffdc222d) : const Color(0xffff333e), spacing: .1),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text('SMTWTFS'[i], style: rounded(25, 850, color: columnColor(i))),
                  ),
                ),
            ],
          ),
        ),
        for (int r = 0; r < rows; r++)
          Expanded(
            child: Row(
              children: [
                for (int i = 0; i < 7; i++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final n = r * 7 + i - offset + 1;
                        if (n < 1 || n > last) return const SizedBox.shrink();
                        final today = n == now.day;
                        return Center(
                          child: Container(
                            width: 43,
                            height: 43,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: today ? red : null),
                            child: Text(
                              '$n',
                              style: rounded(25, 850, color: today ? Colors.white : columnColor(i), spacing: -.65),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

class Dial extends CustomPainter {
  final ClockService clock;
  Dial(this.clock) : super(repaint: clock);

  @override
  bool shouldRepaint(Dial old) => old.clock != clock;

  @override
  void paint(Canvas canvas, Size size) {
    final time = bangkok(clock.now);
    canvas.translate(size.width / 2, size.height / 2);
    final p = Paint()..strokeCap = StrokeCap.round;
    const ink = Color(0xff1d1d1f), orange = Color(0xffff9100);
    canvas.drawCircle(Offset.zero, 172, p..color = Colors.white);

    void label(String s, Offset center, TextStyle style) {
      final t = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      t.paint(canvas, center - Offset(t.width / 2, t.height / 2));
      t.dispose();
    }

    Offset point(double minutes, double len) => Offset.fromDirection(minutes * math.pi / 30 - math.pi / 2, len);
    for (int i = 0; i < 60; i++) {
      final bold = i % 5 == 0;
      canvas.drawLine(
        point(i.toDouble(), 153),
        point(i.toDouble(), 163),
        p
          ..color = bold ? ink : const Color(0xffafafb1)
          ..strokeWidth = 3.6,
      );
      if (bold) label(i == 0 ? '12' : '${i ~/ 5}', point(i.toDouble(), 125), rounded(39, 750, color: ink, spacing: -2));
    }
    final hour = point((time.hour % 12) * 5 + time.minute / 12, 91);
    final minute = point(time.minute + time.second / 60, 156);
    void drawHand(Offset end) {
      canvas.drawLine(
        Offset.zero,
        end,
        p
          ..color = ink
          ..strokeWidth = 5,
      );
      canvas.drawLine(end * (25 / end.distance), end, p..strokeWidth = 12);
    }

    drawHand(hour);
    drawHand(minute);
    canvas.drawCircle(Offset.zero, 10, p);
    final second = point(time.second.toDouble(), 161);
    canvas.drawLine(
      -second * .17,
      second,
      p
        ..strokeWidth = 2.4
        ..color = orange,
    );
    canvas.drawCircle(Offset.zero, 5.5, p);
    canvas.drawCircle(Offset.zero, 2.5, p..color = Colors.white);

    // Keep the 24-hour inset legible without chasing the second hand.
    for (final pos in const [Offset(0, 70), Offset(0, -70), Offset(62, 0), Offset(-62, 0)]) {
      final area = Rect.fromCenter(center: pos, width: 86, height: 43);
      bool clear(Offset hand) {
        for (int i = 1; i <= 156; i++) {
          if (area.contains(hand * (i / 156))) return false;
        }
        return true;
      }

      if (clear(hour) && clear(minute)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: pos, width: 69, height: 27), const Radius.circular(6)),
          p..color = Colors.white,
        );
        label(
          DateFormat('HH:mm', 'en').format(time),
          pos,
          rounded(24, 750, color: const Color(0xff48484a), spacing: -.6),
        );
        break;
      }
    }
  }
}

class Conditions {
  static const point = 'latitude=13.83&longitude=100.56&timezone=Asia%2FBangkok';
  static const sources = {
    'weather':
        'https://api.open-meteo.com/v1/forecast?$point&current=temperature_2m,weather_code&daily=sunrise,sunset,temperature_2m_max,temperature_2m_min&forecast_days=2',
    'air': 'https://air-quality-api.open-meteo.com/v1/air-quality?$point&current=us_aqi,pm2_5',
  };
  final Map<String, Map<String, dynamic>> data = {};
  DateTime? retry;
  int? extreme(String field, DateTime now) {
    final daily = data['weather']?['daily'];
    final dates = daily?['time'];
    final readings = daily?[field];
    if (dates is! List || readings is! List) return null;
    final index = dates.indexOf(DateFormat('yyyy-MM-dd', 'en').format(now));
    if (index < 0 || index >= readings.length || readings[index] is! num) return null;
    return (readings[index] as num).round();
  }

  DateTime boundary(DateTime date, String event, int fallbackHour) {
    final times = data['weather']?['daily']?[event];
    if (times is List) {
      for (final value in times) {
        final time = DateTime.tryParse('${value}Z');
        if (time != null && DateUtils.isSameDay(date, time)) return time;
      }
    }
    return DateTime.utc(date.year, date.month, date.day, fallbackHour);
  }

  bool day(DateTime now) => !now.isBefore(boundary(now, 'sunrise', 6)) && now.isBefore(boundary(now, 'sunset', 18));

  DateTime nextSwitch(DateTime now) {
    final rise = boundary(now, 'sunrise', 6);
    if (now.isBefore(rise)) return rise;
    final set = boundary(now, 'sunset', 18);
    if (now.isBefore(set)) return set;
    return boundary(now.add(const Duration(days: 1)), 'sunrise', 6);
  }

  Map<String, dynamic>? current(String key, DateTime now) {
    final info = data[key]?['current'];
    final time = DateTime.tryParse('${info?['time']}Z');
    if (time == null || now.isBefore(time) || now.difference(time).inMinutes >= (key == 'air' ? 120 : 75)) return null;
    return info;
  }

  Future<bool> refresh(DateTime utc) async {
    if (retry != null && utc.isBefore(retry!)) return false;
    retry = utc.add(const Duration(minutes: 15));
    final prefs = await SharedPreferences.getInstance();
    for (final key in sources.keys) {
      final stored = prefs.getString(key);
      if (stored != null) data[key] ??= jsonDecode(stored);
    }
    await Future.wait(
      sources.entries.map((entry) async {
        final client = http.Client();
        try {
          final request = http.Request('GET', Uri.parse(entry.value))..followRedirects = false;
          final response = await client
              .send(request)
              .then(http.Response.fromStream)
              .timeout(const Duration(seconds: 8));
          if (response.statusCode != 200) return;
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> && decoded['current'] is Map<String, dynamic>) {
            data[entry.key] = decoded;
            await prefs.setString(entry.key, response.body);
          }
        } on Exception {
          // Use only recent cached readings when offline.
        } finally {
          client.close();
        }
      }),
    );
    return true;
  }
}

Widget conditions(Conditions weather, DateTime now) {
  final current = weather.current('weather', now), air = weather.current('air', now);
  final temp = (current?['temperature_2m'] as num?)?.round();
  final code = current?['weather_code'] as int?;
  final aqi = air?['us_aqi'] as int?;
  final pm = air?['pm2_5'] as num?;
  final day = weather.day(now);
  final icon = switch (code) {
    null => Icons.cloud_off_outlined,
    0 => day ? Icons.wb_sunny_rounded : Icons.nightlight_round,
    1 || 2 => day ? Icons.wb_cloudy : Icons.nights_stay,
    3 => Icons.cloud_rounded,
    45 || 48 => Icons.foggy,
    >= 95 => Icons.thunderstorm_rounded,
    >= 71 && <= 77 || 85 || 86 => Icons.ac_unit,
    _ => Icons.water_drop,
  };
  final description = switch (code) {
    null => 'Unavailable',
    0 => 'Clear',
    1 => 'Mostly Clear',
    2 => 'Partly Cloudy',
    3 => 'Overcast',
    45 || 48 => 'Fog',
    >= 95 => 'Thunderstorms',
    >= 71 && <= 77 || 85 || 86 => 'Snow',
    _ => 'Rain',
  };
  final airColor = switch (aqi) {
    null => Colors.white38,
    <= 50 => const Color(0xff64e599),
    <= 100 => const Color(0xffffd65a),
    <= 150 => Colors.orange,
    <= 200 => Colors.redAccent,
    <= 300 => Colors.purpleAccent,
    _ => const Color(0xffaf2458),
  };
  final high = weather.extreme('temperature_2m_max', now);
  final low = weather.extreme('temperature_2m_min', now);
  String degrees(int? value) => value == null ? '—' : '$value°';
  return Padding(
    padding: const EdgeInsets.fromLTRB(41, 35, 31, 29),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Chatuchak', style: rounded(38, 800, spacing: -1.4)),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(degrees(temp), style: rounded(102, 400, spacing: -5.5)),
        ),
        const Spacer(),
        Icon(icon, size: 43, color: code == 0 && day ? const Color(0xffffdb62) : Colors.white),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(description, style: rounded(33, 750, spacing: -.9)),
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('H:${degrees(high)} L:${degrees(low)}', style: rounded(32, 750, spacing: -.6)),
        ),
        const SizedBox(height: 15),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: airColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text('AQI ${aqi ?? "—"}', style: rounded(24, 750)),
              const SizedBox(width: 16),
              Text('PM2.5  ${pm?.toStringAsFixed(1) ?? "—"} µg/m³', style: rounded(23, 700, spacing: -.35)),
            ],
          ),
        ),
      ],
    ),
  );
}
