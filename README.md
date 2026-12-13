# parchord

All your music essentials in one app. parchord starts as a guitar tuner and grows into a full practice toolkit: stem splitting, chord lists, and a player that shows lyrics and chords.

Status: the tuner, the chord library, the metronome, tunings and capo, scales and progressions, the practice tracker, the recorder and looper, and the stem splitter (Android app only) are built and need testing on real phones. The Flutter app is in `app/` (see `app/README.md`).

## Product roadmap

| Phase | Feature | What it does |
| --- | --- | --- |
| 1 (v1) | Guitar tuner | Listens through the microphone, shows the note and how sharp or flat it is. Built. |
| 1 (v1) | Chord library | Every chord in 17 types across 12 keys, with each shape up the neck, finger and note labels, and a strum you can hear. Runs on the phone. Built. |
| 1 (v1) | Metronome | A wooden metronome whose weight slides with the tempo, tap tempo, accented or silent beats, and eighths, triplets or sixteenths, all made on the phone. Built. |
| 1 (v1) | Alternate tunings and capo | Ten tunings in the tuner (standard, lowered, dropped, open and DADGAD), and a capo in the chord library that keeps the chord you hear and shows the shape your hand plays above the capo. Built. |
| 1 (v1) | Scales and chord progressions | Nine scales in every key on a full neck, with the box you practise in lit and played up and down; eleven common progressions in any key, strummed round and round in time with the chord shapes changing as they play. Opened from the Menu, and in the Tools tab. Built. |
| 1 (v1) | Practice tracker | A session timer shown as a record that turns while you play, a ring that fills toward a daily goal, streaks (a day counts after five minutes), this week as level meters and the last twelve weeks as a grid, with Hum cheering you on. Kept in a small file on the phone; nothing leaves it. Built. |
| 1 | Recorder and looper | A recorder with a live waveform, a level meter and a list of takes you can play, loop and delete (with undo), saved as WAV files on the phone. A looper drawn as a stomp pedal: stomp to record, stomp to close the loop, stomp again to stack layers, with a ring of lights showing where you are in the loop, undo, and a timing setting to line layers up on your phone. Takes made in the web preview are kept only until the page reloads. Built. |
| 2 | Stem splitter | Splits a song from your phone into drums, bass, vocals and guitar with everything else, on the phone with the open HT-Demucs model (a one-time 166 MB download in the app). Then a mixer with the four parts drawn as lanes, a fader, mute and solo for each, a loop and one-tap play-along without any part. Android app only; songs are never uploaded. Built. |
| 3 | Chord lists | Shows the chords of a song, detected from audio or taken from a chord library |
| 4 | Player with lyrics and chords | Plays a song with synced lyrics and chords on screen |

Everything in phases 1 and 2 runs on the phone, needs no account and costs nothing to run.

## Proposed stack (proposal, not decided)

- **App:** Flutter (Dart). **Android first** (decided Dec 11, 2026); iOS later from the same codebase, with web or desktop if wanted.
- **Audio input:** `flutter_audio_capture` or `record` to stream raw microphone samples.
- **Backend:** none so far. Stem splitting runs on the phone (decided Dec 12, 2026); a backend may come with chord detection in phase 3.
- **Website:** a full website (decided Dec 11, 2026), built with Astro and Tailwind CSS. See below.

## Pricing

**Free** (decided Dec 11, 2026). The tuner runs on the phone and costs nothing to run. The later features do have running costs: stem splitting and chord detection need a GPU server, and lyrics need a paid licence. To keep the app free, the plan for those phases is to keep the costs small (limits per user, running models on the phone where possible, showing only the user's own lyrics or none), and to revisit pricing before phase 2 if costs grow.

## Website

A full website (decided Dec 11, 2026), kept in this same repo.

### Where it lives

One repo with two folders, so the app and site share one plan, one issue list and one history:

- `app/`: the Flutter app.
- `website/`: the website.

### Stack (proposal)

- Astro with Tailwind CSS, content in Markdown so pages are quick to edit.
- Hosted on a free tier of Netlify, Vercel or Cloudflare Pages, deployed automatically from `main`. GitHub Pages needs a paid GitHub plan for a private repo, so it's left out.

### Pages (proposal)

- **Home:** what parchord is, a screenshot, and a Get it on Google Play button.
- **Features:** the tuner now, with the stem splitter, chord lists and player marked as coming soon.
- **Roadmap:** the four phases and where each stands.
- **News:** release notes and updates.
- **Download:** the Play Store link, with iOS added when it ships.
- **Support:** an FAQ (tuning help, microphone permission) and a contact form or email.
- **Privacy policy:** required by the Play Store, since the app uses the microphone.
- **Terms of use.**

## UI and look

Decided Dec 11, 2026: the app and website use the theme of [appmorphy.com](https://www.appmorphy.com/). Pedalboard and Liner Notes were dropped.

### What we take from appmorphy.com

Read from its stylesheets on Dec 11, 2026.

- **Font:** Inter Tight for everything (free, SIL Open Font License, shipped inside the app). Headings weight 400, letter spacing -0.05em, line height 0.98. Body 16px, weight 400. Code in the system monospace font.
- **Colours:**

| Role | Value |
| --- | --- |
| Background | #1c1d20 |
| Surface (cards, panels, inputs) | #15161c |
| Text | #f3f3f1 |
| Muted text | #8b8e94 |
| Border | rgba(243, 243, 241, 0.12) |
| Accent (links, focus, highlights) | #c3caff |
| Text on accent | #0a0a0a |
| Blue (button dots, glow) | #3446f0 |
| Violet (gradients) | #9b8cff, rgba(155, 140, 255, 0.52) |
| Light section background | #f3f3f1, with #1c1d20 text |

- **Type sizes (desktop):** h1 112px, h3 102px, h2 46px, then 34, 20, 17, 16 (body), 15, 14, 13 and 11px. Below 761px wide, the big headings drop to 46px.
- **Spacing steps:** 6, 8, 10, 12, 14, 18, 24, 32, 40px, and 180px between big sections.
- **Layout:** content up to 1120px wide, centred, 40px side padding (20px on phones). Breakpoints at 1180px, 900px and 761px.
- **Shapes:** pill buttons (fully round ends), 20px corners on cards and inputs (24px on some), 56px rounded top corners on the light section.
- **Shadows:** `0 30px 80px #00000073`; `0 50px 140px -40px #3446f08c, 0 30px 60px -30px #000000b3`; `0 60px 160px -40px #3446f080, 0 40px 100px -30px #000c`.
- **Patterns:** dark page with a blue glow behind the hero, an eyebrow pill above the headline, the headline's last word in a lavender gradient, a white pill button with a blue circle arrow, huge numbered feature rows that fade in, one light section for steps and FAQ, and a closing headline with a big blue circle button.

### What stays parchord's own

The name, logo, every word, every picture and all the code. Morphy's logo, copy, screenshots and artwork belong to its maker, and reusing them could get the site taken down or make people think parchord is Morphy.

### App screens

- **Tuner:** a huge note in Inter Tight, a thin tick meter with a glowing needle, six round string buttons (the picked one is the white pill), a "Listening" card, and a floating pill tab bar.
- **Navigation:** a floating bar with Tools, Splitter, a raised Menu circle in the middle, Simulator and Player. The app opens on Menu. The hamburger at the top holds settings and about only.
- **Menu:** Hum's hello, today's practice and streak, recent tools, favourites (starred on any tool) and every tool in a numbered grid, with Simulator and Player marked Soon, and a "Tune up" pill button.
- **Tools:** the tuner, chords, metronome, scales, progressions, recorder and looper, picked from a row of pills in the header.
- **Chords:** a big chord name, a rosewood neck with pearl block inlays and glass finger dots that slide up the neck between shapes, root and type pickers, a Fingers or Notes switch, and a search for typing a chord name. Tap the neck to strum it.
- **Tempo:** a walnut pyramid metronome with a brass weight that sits higher for slow tempos and points at the tempo on its scale, the tempo with its Italian name, the beats of the bar (tap one for accent, normal or silent), subdivisions drawn as notes, tap tempo, a glass play button, and Hum nodding along.

### Mark and 3D

- **Mark:** a guitar pick in glossy blue glass, the same finish as Morphy's 3D logo. The mockups draw it in 2D as a stand-in.
- **Mascot: Hum,** a drop of blue glass that hums along with your strings (confirmed Dec 12, 2026, over a second idea, Riff, a small glass guitar). Calm, a little shy, happiest when you're in tune. Its face is only two pill eyes and a small mouth.
  - **Moods:** listening (rings ripple out), flat (sinks and squashes, looks down), sharp (stretches up, eyes wide), in tune (glows lavender and smiles).
  - **Where it shows up:** the tuner (live reactions), home (hello), waiting screens (humming while a song splits) and the website hero. Never more than one Hum on a screen.

## Blender asset spec

### Mark (glass pick)

- **Shape:** a guitar pick, rounded triangle pointing down, with a soft fold across one corner.
- **Material:** blue glass, from #8E97FF at the top left to #3446F0 and #1F27A8 at the bottom, a lavender (#C3CAFF) rim light and one bright highlight top left.
- **Delivery:** transparent PNGs at 1024px and 2048px for the app icon, website and store listing, plus a short turntable video for the website.

### Hum (mascot)

- **Shape:** a soft rounded drop, about as wide as it is tall, floating just above the ground with a soft shadow.
- **Material:** the same blue glass as the mark (#C3CAFF highlight, #7884FF, #3446F0, #1F27A8 at the edge), a lavender rim light, one bright highlight top left. Eyes and mouth in #F3F3F1, slightly glowing.
- **Rig:** body squash and stretch, two pill eyes (height, blink, look direction), mouth shapes (none, small smile, small "o", slight frown), and the sound rings as a separate animated mesh.
- **Animations:** idle float, listening (rings ripple out), flat (sink and squash), sharp (stretch up), in tune (glow and smile), hello, humming while waiting.
- **Delivery:** pre-rendered image sequences or a Rive file for the app (smooth on cheap phones, keeps the app small), transparent PNG stills of each mood for the website and store, and a GLB under about 15,000 triangles in case we use live 3D later.

### Guitars

- **Hero guitar (website, store):** a full electric guitar in the same blue glass, lit from behind with the hero's blue glow, rendered as high-resolution stills and a short turntable video.
- **Headstock (optional, tuner screen):** a 3+3 headstock with six separate tuning pegs as their own objects, under about 20,000 triangles, if we later want live 3D in the tuner.

### How 3D ships in the Flutter app

- **Stills and video:** the mark and hero guitar ship as images and video, and Hum as image sequences or Rive, which keeps the app small and smooth on cheap phones.
- **Real-time 3D, if added later:** `flutter_scene` (glTF/GLB on Flutter GPU), with `model_viewer_plus` as the fallback.

## Phase 1: guitar tuner

### Recommendation: build our own pitch detection, on the device

A tuner has to react within a few milliseconds and work offline, so sending audio to a web API would be too slow and would cost money per use. Pitch detection for a single guitar string is a well-solved problem, so building it ourselves is realistic.

- **Algorithm:** YIN, the standard for monophonic pitch detection and accurate enough for tuning. Autocorrelation is a simpler fallback.
- **Shortcut:** `pitch_detector_dart` on pub.dev already implements YIN in Dart. We can start with it and replace it with our own code if we need more control.
- **Flow:** microphone stream → buffer of about 2048 samples at 44.1 kHz → YIN → frequency in Hz → nearest note and cents off → needle display.

### v1 scope

- Standard tuning (E A D G B E), with the string picked automatically.
- Needle or meter showing cents sharp or flat, with an "in tune" signal.
- Microphone permission handling on Android (iOS when it follows).
- Later in v1 if easy: alternate tunings (Drop D, half-step down, open G), a reference A4 setting (440 Hz by default), and chromatic mode.

## Phase 2: stem splitter

Built, in the Android app only (decided Dec 12, 2026: the splitter runs on the phone, with no server or API, and works offline once set up). The plan and the options compared are in the "Parchord stem splitter plan" doc.

- **Model:** HT-Demucs (Meta, MIT licence) as one ONNX file with fp16 weights from Hugging Face (`StemSplitio/htdemucs-onnx`), 166 MB. Training our own model from scratch would need thousands of hours of separated multitracks and weeks of GPU time, so the app uses this open model.
- **Delivery:** downloaded once inside the app when you ask, resumed if it stops, and checked against its SHA-256 before use. It isn't bundled, so the app stays small. It can be removed from the splitter screen. The app's only use of the internet permission is this download.
- **Splitting:** `SplitEngine.kt` decodes the song with Android's MediaCodec (MP3, M4A, WAV, FLAC and more, up to 10 minutes), resamples to 44.1 kHz and runs the model with ONNX Runtime Android in 7.8 s chunks that overlap by a quarter and cross-fade, the same way as the model's reference code. It runs in a foreground service with a progress notification, so it keeps going if you leave the app. Each part is saved as a 16-bit WAV in the app's own storage (about 40 MB per part for a 4-minute song), with an outline of each part for drawing.
- **Quality:** checked in CI (`.github/workflows/splitter-model.yml`) on MUSDB18 test excerpts: median SDR drums 9.3 dB, bass 7.6, guitar and other 4.9, vocals 8.7, the same as the reference code.
- **Parts:** four, drums, bass, vocals and "guitar and more". The six-part model with a guitar stem is weaker on guitar and far slower, so it isn't used yet. Current models don't separate lead from rhythm guitar.
- **Mixer:** `StemPlayer.kt` mixes the four WAVs live through one `AudioTrack`, with a level per part, so faders, mute, solo and loops change the sound at once.
- **Needs a real phone to judge:** how long a split takes and how hot and how much memory it uses on a cheap phone (expected several minutes for a 4-minute song), the notification and background run on each Android version, and how the parts sound.
- The web preview shows a note that the splitter is in the Android app only.

## Chord library (built)

- All 12 roots and 17 chord types (major, minor, 7, maj7, m7, sus2, sus4, 7sus4, add9, 9, 6, m6, dim, dim7, m7♭5, aug, 5), 204 chords in all.
- Open shapes written by hand, plus movable E, A and D shapes, so every chord has several shapes up the neck. Tests check every shape: only the chord's notes, the root in the bass, playable fingering.
- Notes are spelled from intervals, so B♭m shows D♭ and F♯ shows A♯.
- The strum is made on the phone with a plucked string model, and plays through Android's `AudioTrack` (Web Audio in the browser preview). No samples or recordings are used.
- **Capo:** pick a capo fret and the library still names the chord you hear. It shows the open shape your hand plays above the capo (an A at capo 2 is a G shape), with the capo drawn on the neck, then the barre shapes that fit above it. Shapes are for standard tuning.
- Chord shapes are facts about the guitar, so there's no copyright question. No song chord sheets are included.

## Phase 3: chord lists

- Detect chords from audio with an open-source chord recognition model, run on the backend next to the stem splitter.
- Chord sheets written by other people are usually copyrighted, so showing them needs a licensed source.

## Phase 4: player with lyrics and chords

- Play the user's own music files, with detected chords shown in time.
- Lyrics are copyrighted, so displaying them needs a licensed lyrics provider, which usually costs money.

## Open questions

None right now. The look, the theme and the mascot are settled.

## Next steps

1. ~~Scaffold the Flutter app in `app/`, set up for Android.~~ Done.
2. ~~Build the tuner: microphone stream, YIN pitch detection, needle screen.~~ First version done; needs testing on real phones.
3. ~~Build the chord library.~~ Done; needs testing on real phones.
4. ~~Build the metronome.~~ Done; needs testing on real phones.
5. ~~Add alternate tunings and a capo.~~ Done.
6. ~~Build scales and chord progressions.~~ Done.
7. ~~Build the practice tracker.~~ Done.
8. ~~Build the recorder and looper.~~ Done.
9. Scaffold the website in `website/` with the pages above, starting with Home and the privacy policy, using the theme in UI and look.
10. Model Hum, the glass pick mark and the hero guitar in Blender from the specs above.
