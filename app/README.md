# parchord app

The Flutter app, Android first. Version 1 is the guitar tuner.

## What's here

- `lib/pitch/yin.dart`: YIN pitch detection, written for this app (no package, no API). Works on 2048-sample buffers at 44.1 kHz.
- `lib/pitch/notes.dart`: notes, cents and the tunings (Standard, Drop D, Half step down, Open G).
- `lib/tuner/tuner_controller.dart`: turns microphone samples into a steady reading: automatic or picked string, chromatic mode, A4 reference, a median filter and smoothing, and Hum's mood.
- `lib/audio/mic.dart` and `android/app/src/main/kotlin/com/parchord/parchord/MainActivity.kt`: the microphone, read with Android's `AudioRecord` through a platform channel, plus the permission flow.
- `lib/screens/`: Home and Tuner, built from the mockups. Chords and Player show "Soon".
- `lib/widgets/hum.dart` and `lib/widgets/mark.dart`: Hum and the glass pick, drawn in code as 2D stand-ins until the Blender renders exist.
- `lib/theme/parchord_theme.dart`: colours and type from the plan's UI and look section.

The microphone runs only while the Tune tab is open and the app is in front. Sound is analysed on the phone and never saved or sent.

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

Inter Tight comes from the `google_fonts` package, which downloads it the first time the app runs (the reason for the INTERNET permission). To ship it inside the app instead, add the `.ttf` files to `app/assets/google_fonts/` and list that folder under `flutter: assets:` in `pubspec.yaml`; the package then uses them and never goes online.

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
