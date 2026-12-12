// The tools in the app, in the order Home shows them. Facts come from the
// repo README; keep the two in step when a tool changes.
export interface Tool {
  slug: string;
  name: string;
  line: string;
  shot: string;
  shotAlt: string;
  facts: string[];
  android?: boolean;
}

export const tools: Tool[] = [
  {
    slug: 'tuner',
    name: 'Tuner',
    line: 'Pluck a string. The note, the cents and Hum tell you which way to turn.',
    shot: 'tuner',
    shotAlt: 'The tuner showing D3 in tune, with a cents meter and a 3+3 headstock',
    facts: [
      'Pitch detection written for parchord, running on the phone in a few milliseconds',
      'Picks the string for you, or tap one on the headstock',
      'Chromatic mode and an A4 reference you can move from 440 Hz',
    ],
  },
  {
    slug: 'chords',
    name: 'Chords',
    line: '204 chords, every shape up the neck, and a strum you can hear.',
    shot: 'chords',
    shotAlt: 'A C major chord on a rosewood neck with glass finger dots',
    facts: [
      '12 keys and 17 chord types, from major to m7♭5',
      'Notes spelled properly, so B♭m shows D♭, not C♯',
      'Search by name, switch between fingers and notes',
    ],
  },
  {
    slug: 'metronome',
    name: 'Metronome',
    line: 'A walnut metronome whose brass weight slides with the tempo.',
    shot: 'metronome',
    shotAlt: 'A wooden pyramid metronome at 96 bpm, Moderato',
    facts: [
      'Tap tempo, and each beat set to accent, normal or silent',
      'Eighths, triplets or sixteenths',
      'Every bar made as one sound, so the clicks keep exact time',
    ],
  },
  {
    slug: 'tunings',
    name: 'Tunings and capo',
    line: 'Ten tunings in the tuner, and a capo that keeps the chord you hear.',
    shot: 'tunings',
    shotAlt: 'The list of tunings: standard, half step down, Drop D, open G and more',
    facts: [
      'Standard, half and whole step down, Drop D, Drop C, open G, D, E and C, and DADGAD',
      'Put a capo on fret 2 and an A shows up as the G shape your hand plays',
    ],
  },
  {
    slug: 'scales',
    name: 'Scales and progressions',
    line: 'Nine scales on a full neck, and eleven progressions that strum in time.',
    shot: 'scales',
    shotAlt: 'A minor pentatonic on the neck with the practice box lit',
    facts: [
      'The box you practise in is lit, and played up and down',
      'Progressions in any key, with the chord shapes changing as they play',
    ],
  },
  {
    slug: 'practice',
    name: 'Practice tracker',
    line: 'A record that turns while you play, and a ring that fills toward today’s goal.',
    shot: 'practice',
    shotAlt: 'A turning vinyl record timer at 7:34 with a six day streak',
    facts: [
      'Streaks count a day after five minutes',
      'This week as level meters, the last twelve weeks as a grid',
      'Kept in a small file on your phone',
    ],
  },
  {
    slug: 'looper',
    name: 'Recorder and looper',
    line: 'Record takes, or stomp a pedal to stack loops on top of each other.',
    shot: 'looper',
    shotAlt: 'A blue stomp pedal looper adding a second layer',
    facts: [
      'A live waveform and level meter while you record',
      'Stomp to record, stomp to close the loop, stomp again to add a layer',
      'A timing setting that lines layers up on your phone',
    ],
  },
  {
    slug: 'splitter',
    name: 'Stem splitter',
    line: 'Pull a song apart into drums, bass, vocals and guitar, then play along without one.',
    shot: 'splitter',
    shotAlt: 'A mixer with four lanes: guitar and more, vocals, bass and drums',
    facts: [
      'Runs on the phone with the open HT-Demucs model; songs are never uploaded',
      'A fader, mute and solo for each part, and a loop',
      'Android app only',
    ],
    android: true,
  },
];

export const previewUrl = 'https://adriantulabut5747.github.io/parchord/';
export const repoUrl = 'https://github.com/adriantulabut5747/parchord';
export const issuesUrl = 'https://github.com/adriantulabut5747/parchord/issues';
export const apkUrl = 'https://github.com/adriantulabut5747/parchord/actions/workflows/android.yml';
