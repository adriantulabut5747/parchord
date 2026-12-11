import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../storage/store.dart';

/// Practice time, day by day, kept on the phone.
///
/// A session runs on the wall clock from when you start it, so it keeps
/// counting while the screen is off or the phone is in your pocket, and it
/// carries on if the app is closed and opened again.
class PracticeLog extends ChangeNotifier {
  PracticeLog({required this.store, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Store store;
  final DateTime Function() _clock;

  static const fileName = 'practice.json';

  /// A day counts toward the streak once you've played this long.
  static const streakSeconds = 5 * 60;

  /// A session left running counts this much at most.
  static const maxSession = Duration(hours: 4);

  static const minGoal = 5, maxGoal = 120;

  final Map<String, int> _days = {};
  int _goal = 15;
  DateTime? _startedAt;
  int _lastSession = 0;
  bool _loaded = false;

  bool get loaded => _loaded;
  bool get running => _startedAt != null;
  int get goalMinutes => _goal;
  DateTime? get startedAt => _startedAt;

  /// Seconds the last finished session lasted.
  int get lastSessionSeconds => _lastSession;

  DateTime get now => _clock();

  static String keyOf(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> load() async {
    try {
      final text = await store.read(fileName);
      if (text != null && text.isNotEmpty) _decode(text);
    } catch (_) {
      // A missing or damaged file starts a fresh log rather than a crash.
    }
    if (_disposed) return;
    _loaded = true;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map) return;
    final goal = json['goal'];
    if (goal is int) _goal = goal.clamp(minGoal, maxGoal);
    final days = json['days'];
    if (days is Map) {
      for (final e in days.entries) {
        final v = e.value;
        if (e.key is String && v is int && v > 0) _days[e.key as String] = v;
      }
    }
    final started = json['startedAt'];
    if (started is String) _startedAt = DateTime.tryParse(started);
  }

  Future<void> _save() async {
    final text = jsonEncode({
      'v': 1,
      'goal': _goal,
      'days': _days,
      if (_startedAt != null) 'startedAt': _startedAt!.toIso8601String(),
    });
    try {
      await store.write(fileName, text);
    } catch (_) {}
  }

  void start() {
    if (running) return;
    _startedAt = now;
    notifyListeners();
    _save();
  }

  /// Ends the session and adds it to the days it ran over.
  void stop() {
    final start = _startedAt;
    if (start == null) return;
    var end = now;
    if (end.isBefore(start)) end = start;
    if (end.difference(start) > maxSession) end = start.add(maxSession);
    _lastSession = end.difference(start).inSeconds;
    _bank(start, end);
    _startedAt = null;
    notifyListeners();
    _save();
  }

  void toggle() => running ? stop() : start();

  /// Splits [start] to [end] at midnight, so a late session counts on both
  /// days.
  void _bank(DateTime start, DateTime end) {
    var from = start;
    while (from.isBefore(end)) {
      final next = _day(from).add(const Duration(days: 1));
      final to = next.isBefore(end) ? next : end;
      final s = to.difference(from).inSeconds;
      if (s > 0) _days.update(keyOf(from), (v) => v + s, ifAbsent: () => s);
      from = to;
    }
  }

  void setGoal(int minutes) {
    final g = minutes.clamp(minGoal, maxGoal);
    if (g == _goal) return;
    _goal = g;
    notifyListeners();
    _save();
  }

  /// Seconds the running session has lasted so far, capped like [stop].
  int get sessionSeconds {
    final start = _startedAt;
    if (start == null) return 0;
    final s = now.difference(start).inSeconds;
    return s.clamp(0, maxSession.inSeconds);
  }

  /// Practice on [day], counting the part of the running session that falls
  /// on it.
  int secondsOn(DateTime day) {
    var s = _days[keyOf(day)] ?? 0;
    final start = _startedAt;
    if (start != null) {
      var end = now;
      if (end.difference(start) > maxSession) end = start.add(maxSession);
      final d0 = _day(day), d1 = d0.add(const Duration(days: 1));
      final a = start.isAfter(d0) ? start : d0;
      final b = end.isBefore(d1) ? end : d1;
      if (b.isAfter(a)) s += b.difference(a).inSeconds;
    }
    return s;
  }

  int get todaySeconds => secondsOn(now);

  double get todayProgress => todaySeconds / (_goal * 60);

  bool get goalMet => todaySeconds >= _goal * 60;

  /// Days in a row with at least five minutes. Today only counts once it
  /// has its five minutes, but an empty today doesn't break the streak yet.
  int get streak {
    var day = _day(now);
    if (secondsOn(day) < streakSeconds) day = day.subtract(const Duration(days: 1));
    var n = 0;
    while (secondsOn(day) >= streakSeconds) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }

  bool get streakNeedsToday => streak > 0 && secondsOn(now) < streakSeconds;

  int get bestStreak {
    final counted = <DateTime>[
      for (final e in _days.entries)
        if (e.value >= streakSeconds) DateTime.parse(e.key),
    ];
    if (secondsOn(now) >= streakSeconds) counted.add(_day(now));
    final days = counted.toSet().toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final d in days) {
      run = prev != null && DateTime(prev.year, prev.month, prev.day + 1) == d ? run + 1 : 1;
      best = math.max(best, run);
      prev = d;
    }
    return best;
  }

  int get totalSeconds {
    var s = 0;
    for (final v in _days.values) {
      s += v;
    }
    return s + sessionSeconds;
  }

  /// The last [n] days, oldest first, ending today.
  List<({DateTime day, int seconds})> lastDays(int n) {
    final today = _day(now);
    return [
      for (var i = n - 1; i >= 0; i--)
        (
          day: DateTime(today.year, today.month, today.day - i),
          seconds: secondsOn(DateTime(today.year, today.month, today.day - i)),
        ),
    ];
  }

  /// What Hum says about it.
  String get humLine {
    final s = streak;
    if (running) {
      return goalMet
          ? 'Past your goal and still going. Hum is dancing.'
          : 'Hum is listening. Keep playing.';
    }
    if (goalMet) {
      return s > 1
          ? 'Goal done, $s days in a row. Hum is proud.'
          : 'Goal done for today. Hum is proud.';
    }
    if (streakNeedsToday) return 'Five minutes today keeps your $s-day streak going.';
    if (totalSeconds == 0) return 'Start a session and Hum will keep count.';
    final left = ((_goal * 60 - todaySeconds) / 60).ceil();
    return s > 0
        ? 'Day $s. $left more minutes to today\'s goal.'
        : '$left minutes to today\'s goal.';
  }
}

/// "1 h 20 min", "12 min", "45 s".
String formatPractice(int seconds) {
  if (seconds < 60) return '$seconds s';
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}
