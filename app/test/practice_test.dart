import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/practice/practice_log.dart';
import 'package:parchord/storage/store.dart';

void main() {
  late DateTime now;
  late MemoryStore store;
  PracticeLog make() => PracticeLog(store: store, clock: () => now);

  setUp(() {
    now = DateTime(2026, 12, 11, 19, 0);
    store = MemoryStore();
  });

  test('a session counts on the wall clock and is saved', () async {
    final log = make();
    await log.load();
    log.start();
    now = now.add(const Duration(minutes: 12));
    expect(log.todaySeconds, 12 * 60);
    log.stop();
    expect(log.lastSessionSeconds, 12 * 60);
    await Future<void>.delayed(Duration.zero);
    final saved = jsonDecode(store.files[PracticeLog.fileName]!) as Map;
    expect((saved['days'] as Map)['2026-12-11'], 720);
    expect(saved.containsKey('startedAt'), isFalse);

    final again = make();
    await again.load();
    expect(again.todaySeconds, 720);
  });

  test('a running session survives the app closing', () async {
    final log = make();
    await log.load();
    log.start();
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(minutes: 30));
    final reopened = make();
    await reopened.load();
    expect(reopened.running, isTrue);
    expect(reopened.todaySeconds, 1800);
  });

  test('a session across midnight counts on both days', () async {
    now = DateTime(2026, 12, 11, 23, 50);
    final log = make();
    await log.load();
    log.start();
    now = DateTime(2026, 12, 12, 0, 20);
    log.stop();
    expect(log.secondsOn(DateTime(2026, 12, 11)), 600);
    expect(log.secondsOn(DateTime(2026, 12, 12)), 1200);
  });

  test('a forgotten session counts four hours at most', () async {
    final log = make();
    await log.load();
    log.start();
    now = now.add(const Duration(hours: 9));
    expect(log.sessionSeconds, 4 * 3600);
    log.stop();
    expect(log.totalSeconds, 4 * 3600);
  });

  test('streaks need five minutes a day, and today can still be played', () async {
    store.files[PracticeLog.fileName] = jsonEncode({
      'days': {'2026-12-08': 600, '2026-12-09': 200, '2026-12-10': 900, '2026-12-07': 1200},
    });
    final log = make();
    await log.load();
    // The 9th had under five minutes, so the streak is just the 10th.
    expect(log.streak, 1);
    expect(log.streakNeedsToday, isTrue);
    expect(log.bestStreak, 2);
    log.start();
    now = now.add(const Duration(minutes: 6));
    expect(log.streak, 2);
    expect(log.streakNeedsToday, isFalse);
  });

  test('goal and Hum', () async {
    final log = make();
    await log.load();
    expect(log.humLine, contains('Start a session'));
    log.setGoal(500);
    expect(log.goalMinutes, PracticeLog.maxGoal);
    log.setGoal(10);
    log.start();
    now = now.add(const Duration(minutes: 11));
    log.stop();
    expect(log.goalMet, isTrue);
    expect(log.humLine, contains('Goal done'));
  });

  test('a damaged file starts fresh', () async {
    store.files[PracticeLog.fileName] = '{not json';
    final log = make();
    await log.load();
    expect(log.loaded, isTrue);
    expect(log.totalSeconds, 0);
  });

  test('formats time like a person', () {
    expect(formatPractice(42), '42 s');
    expect(formatPractice(12 * 60), '12 min');
    expect(formatPractice(3600), '1 h');
    expect(formatPractice(80 * 60), '1 h 20 min');
  });
}
