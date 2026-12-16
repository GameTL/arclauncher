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
const minute = Duration(minutes: 1);
DateTime bangkok(DateTime time) => time.toUtc().add(const Duration(hours: 7));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData.dark(), home: const FamilyHome()));
}

class FamilyHome extends StatefulWidget {
  const FamilyHome({super.key});
  @override
  State<FamilyHome> createState() => _FamilyHomeState();
}

class _FamilyHomeState extends State<FamilyHome> with WidgetsBindingObserver {
  final channel = FLauncherChannel();
  final clock = ClockService();
  final gear = FocusNode();
  final nodes = List.generate(apps.length, (_) => FocusNode());
  late final banners = apps.keys.map(channel.getApplicationBanner).toList();
  final weather = Conditions();
  int selected = 0;
  bool visible = false;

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
    clock.subscribe(minute);
    clock.refresh();
  }

  void refresh() {
    if (!visible) return;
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
      clock.unsubscribe(minute);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FLauncherChannel.setClockChangedHandler(null);
    FLauncherChannel.setHomePressedHandler(null);
    clock.dispose();
    gear.dispose();
    for (final node in nodes) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult handle(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      gear.requestFocus();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      nodes[selected].requestFocus();
    } else if (!gear.hasFocus && (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight)) {
      final delta = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
      nodes[(selected + delta).clamp(0, 2)].requestFocus();
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA) {
      if (event is KeyDownEvent) {
        if (gear.hasFocus) {
          channel.openSettings();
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
    final day = weather.day(now);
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
                    Positioned.fill(child: Image.asset('assets/market.jpg', fit: BoxFit.cover)),
                    Positioned.fill(child: ColoredBox(color: day ? const Color(0x36050c16) : const Color(0x89040a19))),
                    Positioned(
                      left: 62,
                      top: 46,
                      child: Focus(
                        focusNode: gear,
                        onFocusChange: (_) => setState(() {}),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: gear.hasFocus ? Colors.white : Colors.black38,
                          ),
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
                      left: 300,
                      top: 165,
                      child: Row(
                        children: [
                          glass(
                            day,
                            CustomPaint(size: const Size.square(400), painter: Dial(now)),
                            dark: !day,
                          ),
                          const SizedBox(width: 60),
                          glass(day, conditions(weather, now), weather: true),
                          const SizedBox(width: 60),
                          glass(day, calendar(now, day), dark: !day),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 280,
                      top: 700,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(62),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                          child: ColoredBox(
                            color: day ? const Color(0x56ffffff) : const Color(0x50c6ccdc),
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
    final active = nodes[i].hasFocus;
    return Focus(
      focusNode: nodes[i],
      autofocus: i == 0,
      onFocusChange: (focused) {
        if (focused) setState(() => selected = i);
      },
      child: AnimatedScale(
        scale: active ? 1.045 : 1.0,
        duration: const Duration(milliseconds: 135),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: 400,
          height: 225,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (active)
                Positioned.fill(
                  left: -11,
                  top: -11,
                  right: -11,
                  bottom: -11,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(36),
                      border: Border.all(color: Colors.white, width: 6),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 20)],
                    ),
                  ),
                ),
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(25),
                  child: FutureBuilder<Uint8List>(
                    future: banners[i],
                    builder: (context, snapshot) {
                      final bytes = snapshot.data;
                      if (bytes != null && bytes.isNotEmpty)
                        return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
                      return ColoredBox(
                        color: const Color(0xff15151a),
                        child: Center(child: Text(apps.values.elementAt(i), style: const TextStyle(fontSize: 44))),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget glass(bool day, Widget body, {bool dark = false, bool weather = false}) {
  final tone = weather
      ? (day ? const Color(0xcf2773b3) : const Color(0xcc192b51))
      : dark
      ? const Color(0xd0212127)
      : const Color(0xeaffffff);
  return RepaintBoundary(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(78),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 25, sigmaY: 25),
        child: Container(
          width: 400,
          height: 400,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(Colors.white.withValues(alpha: weather ? .14 : .04), tone),
                tone,
              ],
            ),
          ),
          child: body,
        ),
      ),
    ),
  );
}

Widget calendar(DateTime now, bool day) {
  final ink = day ? Colors.black : Colors.white;
  const red = Color(0xffff453a);
  final offset = DateTime.utc(now.year, now.month).weekday % 7;
  final last = DateTime.utc(now.year, now.month + 1, 0).day;
  final rows = math.max(5, (last + offset + 6) ~/ 7);
  return Padding(
    padding: const EdgeInsets.fromLTRB(28, 25, 28, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Text(
            DateFormat('MMMM', 'en').format(now),
            style: const TextStyle(color: red, fontWeight: FontWeight.w600, fontSize: 37, letterSpacing: -1),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final label in 'SMTWTFS'.split(''))
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ink.withValues(alpha: .62)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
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
                              style: TextStyle(
                                color: today
                                    ? Colors.white
                                    : i == 0
                                    ? red
                                    : ink,
                                fontSize: 27,
                                fontWeight: FontWeight.w500,
                              ),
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
  final DateTime time;
  Dial(this.time);
  @override
  bool shouldRepaint(Dial old) => old.time.minute != time.minute || old.time.hour != time.hour;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(200, 200);
    final p = Paint()..strokeCap = StrokeCap.round;
    const ink = Color(0xff141416);
    canvas.drawCircle(Offset.zero, 177, p..color = const Color(0xfffffefd));
    void label(String s, Offset center, double font, Color color, FontWeight weight) {
      final t = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(color: color, fontSize: font, fontWeight: weight, letterSpacing: -.7),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      t.paint(canvas, center - Offset(t.width / 2, t.height / 2));
    }

    Offset point(double minutes, double len) => Offset.fromDirection(minutes * math.pi / 30 - math.pi / 2, len);
    for (int i = 0; i < 60; i++) {
      final bold = i % 5 == 0;
      canvas.drawLine(
        point(i.toDouble(), bold ? 153 : 159),
        point(i.toDouble(), 166),
        p
          ..color = bold ? ink : Colors.black38
          ..strokeWidth = bold ? 3.5 : 1.8,
      );
      if (bold) label(i == 0 ? '12' : '${i ~/ 5}', point(i.toDouble(), 133), 30, ink, FontWeight.w500);
    }
    final hour = point((time.hour % 12) * 5 + time.minute / 12, 79);
    final minute = point(time.minute.toDouble(), 111);
    canvas.drawLine(
      -hour * .11,
      hour,
      p
        ..color = ink
        ..strokeWidth = 10,
    );
    canvas.drawLine(-minute * .09, minute, p..strokeWidth = 6);
    canvas.drawCircle(Offset.zero, 7, p..color = const Color(0xffff8b16));
    // Keep the 24-hour readout away from both hands, including at 12:30.
    for (final pos in const [Offset(0, 73), Offset(0, -73), Offset(67, 0), Offset(-67, 0)]) {
      final area = Rect.fromCenter(center: pos, width: 100, height: 50);
      bool clear(Offset hand) {
        for (int i = 1; i <= 112; i++) {
          if (area.contains(hand * (i / 112))) return false;
        }
        return true;
      }

      if (clear(hour) && clear(minute)) {
        label(DateFormat('HH:mm').format(time), pos, 26, const Color(0xff47474c), FontWeight.w600);
        break;
      }
    }
  }
}

class Conditions {
  static const point = 'latitude=13.83&longitude=100.56&timezone=Asia%2FBangkok';
  static const sources = {
    'weather':
        'https://api.open-meteo.com/v1/forecast?$point&current=temperature_2m,weather_code&daily=sunrise,sunset&forecast_days=1',
    'air': 'https://air-quality-api.open-meteo.com/v1/air-quality?$point&current=us_aqi,pm2_5',
  };
  final Map<String, Map<String, dynamic>> data = {};
  DateTime? retry;
  bool day(DateTime now) {
    final daily = data['weather']?['daily'];
    if (daily != null) {
      final rise = DateTime.tryParse('${daily['sunrise']?[0]}Z');
      final set = DateTime.tryParse('${daily['sunset']?[0]}Z');
      if (rise != null && set != null && rise.difference(now).inHours.abs() < 24 && rise.day == now.day) {
        return !now.isBefore(rise) && now.isBefore(set);
      }
    }
    return now.hour >= 6 && now.hour < 18;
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
    1 => 'Mostly clear',
    2 => 'Partly cloudy',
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
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 28),
    child: DefaultTextStyle(
      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w500),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Chatuchak', style: TextStyle(fontSize: 36, letterSpacing: -1)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                temp == null ? '—' : '$temp°',
                style: const TextStyle(fontWeight: FontWeight.w300, fontSize: 106, height: 1.1, letterSpacing: -5),
              ),
              Icon(icon, size: 84, color: code == 0 ? const Color(0xffffd65a) : Colors.white),
            ],
          ),
          Text(description, style: const TextStyle(fontSize: 28)),
          const Spacer(),
          const Divider(color: Colors.white30),
          Row(
            children: [
              const Text('US AQI'),
              const Spacer(),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(color: airColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 14),
              Text('${aqi ?? "—"}'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('PM2.5'),
              const Spacer(),
              Text(pm?.toStringAsFixed(1) ?? '—'),
              const Text(' µg/m³', style: TextStyle(fontSize: 22, color: Colors.white70)),
            ],
          ),
        ],
      ),
    ),
  );
}
