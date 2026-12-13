/// Every tool in parchord, in the order the Menu lists them.
enum ToolId {
  tuner('01', 'Tuner', 'Tune any string by ear or by tap.'),
  chords('02', 'Chords', '204 chords, every shape up the neck.'),
  metronome('03', 'Metronome', 'Tap the tempo, set the accents, keep time.'),
  scales('04', 'Scales', 'Every key on the neck, played up and back down.'),
  progressions('05', 'Progressions', 'The changes behind thousands of songs, in any key.'),
  practice('06', 'Practice', 'A daily goal, streaks, and Hum keeping count.'),
  recorder('07', 'Recorder', 'Catch an idea before it slips away.'),
  looper('08', 'Looper', 'Stomp, play, stack layers. A band of one.'),
  splitter('09', 'Splitter', 'Drums, bass, guitar and vocals apart.'),
  simulator('10', 'Simulator', 'Drums and guitar to play on the screen.', soon: true),
  player('11', 'Player', 'Your songs with lyrics and chords.', soon: true);

  const ToolId(this.number, this.title, this.description, {this.soon = false});

  final String number;
  final String title;
  final String description;

  /// Not built yet: shown with a Soon tag.
  final bool soon;

  /// The tools that live in the Tools tab, in the order of its switcher.
  static const inToolsTab = [tuner, chords, metronome, scales, progressions, recorder, looper];

  bool get isInToolsTab => inToolsTab.contains(this);

  static ToolId? byName(String name) {
    for (final t in values) {
      if (t.name == name) return t;
    }
    return null;
  }
}
