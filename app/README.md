# parchord app

The Flutter app, Android first. Version 1 is the guitar tuner and the chord library.

## What's here

- `lib/pitch/yin.dart`: YIN pitch detection, written for this app (no package, no API). Works on 2048-sample buffers at 44.1 kHz.
- `lib/theory/scales.dart`: scales, their boxes on the neck, and progressions written as Roman numerals and spelled in any key.
- `lib/screens/scales_screen.dart` and `lib/screens/progressions_screen.dart`: two of the tools in the Tools tab, with `lib/widgets/scale_neck.dart` drawing the neck.
- `lib/practice/practice_log.dart` and `lib/screens/practice_screen.dart`: practice sessions, streaks and the daily goal, saved through `lib/storage/store.dart` (a small file in the app's own folder on Android, local storage on the web preview).
- `lib/recorder/` and `lib/screens/recorder_screen.dart`, `lib/screens/looper_screen.dart`: the recorder (takes saved as 16-bit WAV through the store) and the looper (layers mixed on the phone and played as one loop; the speaker swaps in the new mix without a gap). `lib/recorder/wav.dart` reads and writes WAV.
- `lib/pitch/notes.dart`: notes, cents and the ten tunings (standard, half and whole step down, Drop D, Drop C, Open G, D, E and C, DADGAD).
- `lib/tuner/tuner_controller.dart`: turns microphone samples into a steady reading: automatic or picked string, chromatic mode, A4 reference, a median filter and smoothing, and Hum's mood.
- `lib/audio/mic.dart` and `android/app/src/main/kotlin/com/parchord/parchord/MainActivity.kt`: the microphone, read with Android's `AudioRecord` through a platform channel, plus the permission flow.
- `lib/chords/`: chord spelling from intervals (`chord_theory.dart`), every shape for every chord (`voicings.dart`) and the screen's state, including chord-name search (`chord_library.dart`).
- `lib/widgets/chord_diagram.dart`: the neck drawing, with the slide between shapes and the strings shaking when strummed.
- `lib/audio/synth.dart` and `lib/audio/speaker.dart`: a plucked-string synth for the strum, played through `AudioTrack` on Android (the `parchord/speaker` channel in `MainActivity.kt`) and Web Audio in the browser.
- `lib/metronome/metronome.dart` and `lib/widgets/pendulum.dart`: the metronome. Each bar is made in code as one sound and looped by the speaker, so the clicks keep exact time; the screen reads the position every frame to swing the arm.
- `lib/screens/`: the Menu (where the app opens) and every tool. `soon_screen.dart` stands in for Simulator and Player until they're built.
- `lib/widgets/nav.dart`: the bottom bar (Tools, Splitter, the raised Menu circle, Simulator, Player) and the Tools tab's row of tools in the header. `lib/app.dart` holds the shell and the hamburger's settings sheet.
- `lib/menu/`: every tool in one list (`tools.dart`), and the Menu's recent tools and favourites, kept in `menu.json` (`menu_prefs.dart`).
- `lib/storage/app_settings.dart`: keeps the tuning the tuner opens on, the A4 reference and left-handed chords in `settings.json`.
- `lib/widgets/hum.dart` and `lib/widgets/mark.dart`: Hum and the glass pick, drawn in code as 2D stand-ins until the Blender renders exist.
- `lib/theme/parchord_theme.dart`: colours and type from the plan's UI and look section.

The microphone runs only while the tuner is on screen (Tools, then Tuner) and the app is in front, or while you record. Sound is analysed on the phone and never saved or sent.

## Run it

```sh
cd app
flutter pub get
flutter test           # pitch detection, tuner logic and screens
flutter run            # on a connected Android phone
flutter build apk --release   # test build, signed with the debug key
```

GitHub Actions builds the same APK on every push that touches `app/` (see `.github/workflows/android.yml`) and attaches it to the run as `parchord-android-apk`.

## Fonts

Inter Tight ships inside the app (`assets/fonts/`, SIL Open Font License), so the app needs no internet permission. Inter Tight has no ♯ ♭ ♮ signs, so `NotoMusic-Accidentals.ttf` adds them: three signs from Noto Music (also OFL), resized to sit next to Inter Tight capitals by `tool/fonts/make_accidentals.py`.

## Screenshots

`flutter test tool/screens_test.dart --update-goldens` draws every screen at phone, small phone and tablet sizes into a `shots` folder next to the repo, with the real fonts. Set `SHOTS` to a pattern to draw only some, for example `SHOTS=chords`.

## Launcher icons

`flutter test tool/render_icons_test.dart` redraws the launcher icons from the 2D pick. Swap in renders of the Blender pick when they're ready.

## Web preview

The same app also runs in a browser. `.github/workflows/pages.yml` builds it on
every push to `main` or `app-tuner-v1` and publishes it to the `gh-pages`
branch. GitHub Pages serves that branch at
https://adriantulabut5747.github.io/parchord/ once Pages is switched on
(Settings > Pages > Deploy from a branch > `gh-pages`, folder `/ (root)`).

The browser asks for the microphone the first time you open the tuner. Pages
is served over HTTPS, which browsers require for microphone access.
