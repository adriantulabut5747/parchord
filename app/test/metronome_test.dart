import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/audio/synth.dart';
import 'package:parchord/metronome/metronome.dart';
import 'package:parchord/widgets/pendulum.dart';

void main() {
  late SilentSpeaker speaker;
  late Duration now;
  Metronome make() => Metronome(speaker: speaker, clock: () => now, debounce: Duration.zero);

  setUp(() {
    speaker = SilentSpeaker();
    now = Duration.zero;
  });

  test('starts at 96 in four with the first beat accented', () {
    final m = make();
    expect(m.bpm, 96);
    expect(m.levels, [BeatLevel.accent, BeatLevel.normal, BeatLevel.normal, BeatLevel.normal]);
    expect(m.playing, isFalse);
    expect(m.position, isNull);
  });

  test('playing loops exactly one bar, and stopping ends the loop', () {
    final m = make()..setBpm(120);
    m.start();
    expect(speaker.looping, isNotNull);
    expect(speaker.looping!.length, 88200, reason: '4 beats at 120 bpm is 2 seconds');
    m.stop();
    expect(speaker.looping, isNull);
  });

  test('changes while playing remake the loop', () {
    final m = make()..start();
    final first = speaker.looping;
    m.setBeats(3);
    expect(speaker.looping, isNot(same(first)));
    expect(speaker.looping!.length, (3 * 60 / 96 * 44100).round());
  });

  test('tempo stays between 30 and 260', () {
    final m = make();
    m.setBpm(10);
    expect(m.bpm, 30);
    m.setBpm(999);
    expect(m.bpm, 260);
    m.nudge(-5);
    expect(m.bpm, 255);
  });

  test('tap tempo follows the taps and resets after a pause', () {
    final m = make();
    for (var i = 0; i < 4; i++) {
      now = Duration(milliseconds: 500 * i);
      m.tap();
    }
    expect(m.bpm, 120);
    // A long pause, then a slower count.
    for (var i = 0; i < 3; i++) {
      now = Duration(milliseconds: 10000 + 750 * i);
      m.tap();
    }
    expect(m.bpm, 80);
    expect(m.tapCount, 3);
  });

  test('beats cycle accent, normal, silent', () {
    final m = make();
    m.cycleLevel(1);
    expect(m.levels[1], BeatLevel.silent);
    m.cycleLevel(1);
    expect(m.levels[1], BeatLevel.accent);
    m.setBeats(6);
    expect(m.levels.length, 6);
    expect(m.levels[1], BeatLevel.accent, reason: 'growing the bar keeps the beats you set');
  });

  test('position counts beats from the start of the loop', () {
    final m = make()..setBpm(60);
    m.start();
    now = const Duration(milliseconds: 2500);
    final p = m.position!;
    expect(p.beat, 2);
    expect(p.phase, closeTo(0.5, 1e-9));
    now = const Duration(milliseconds: 4200);
    expect(m.position!.beat, 0);
  });

  test('a silent beat makes no click', () {
    final synth = Synth();
    final bar = synth.bar(bpm: 60, beats: 2, levels: [2, 0]);
    double peak(int from, int to) {
      var p = 0.0;
      for (var i = from; i < to; i++) {
        if (bar[i].abs() > p) p = bar[i].abs();
      }
      return p;
    }

    expect(peak(0, 4410), greaterThan(0.3));
    expect(peak(44100, 48510), 0);
  });

  test('tempo names follow the classic markings', () {
    expect(Metronome.tempoName(40).$1, 'Grave');
    expect(Metronome.tempoName(76).$1, 'Andante');
    expect(Metronome.tempoName(120).$1, 'Allegro');
    expect(Metronome.tempoName(180).$1, 'Presto');
  });

  test('the weight rides higher for slower tempos, like a real metronome', () {
    expect(PendulumPainter.weightAt(40), greaterThan(PendulumPainter.weightAt(120)));
    expect(PendulumPainter.weightAt(30), closeTo(0.86, 1e-9));
    expect(PendulumPainter.weightAt(260), closeTo(0.24, 1e-9));
  });
}
