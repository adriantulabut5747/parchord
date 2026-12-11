# parchord

All your music essentials in one app. parchord starts as a guitar tuner and grows into a full practice toolkit: stem splitting, chord lists, and a player that shows lyrics and chords.

Status: planning. No app code yet.

## Product roadmap

| Phase | Feature | What it does |
| --- | --- | --- |
| 1 (v1) | Guitar tuner | Listens through the microphone, shows the note and how sharp or flat it is |
| 2 | Stem splitter | Splits a song into drums, bass, vocals, guitar and other parts |
| 3 | Chord lists | Shows the chords of a song, detected from audio or taken from a chord library |
| 4 | Player with lyrics and chords | Plays a song with synced lyrics and chords on screen |

## Proposed stack (proposal, not decided)

- **App:** Flutter (Dart). **Android first** (decided Dec 11, 2026); iOS later from the same codebase, with web or desktop if wanted.
- **Audio input:** `flutter_audio_capture` or `record` to stream raw microphone samples.
- **Backend (from phase 2):** a small Python service for heavy audio work, since stem splitting is too heavy for most phones.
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

## UI and look (proposal, not decided)

First mockups exist for the tuner screen, the app home screen and the website home page. They use this proposed look, which will change once preferences are in:

- **Theme:** dark by default, easy to read on a dim stage.
- **Colours:** near-black ground (#0E1013), teal (#2DD4BF) for in tune and main actions, orange (#F5A524) for out of tune.
- **Type:** Space Grotesk for headings and the big note, Inter for text.
- **App navigation:** a bottom bar with Home, Tuner, Chords and Player. Features not built yet show as Coming soon.
- **Tuner screen:** tuning picker, large note and frequency, a needle gauge from -50 to +50 cents, a plain-words status (for example "6 cents flat, tighten"), and six string buttons with auto detect.

Still to settle: vibe, colours, dark or light, apps whose look you like, and a logo.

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

- Use an open-source source separation model such as Demucs on the backend. Its six-stem variant separates drums, bass, vocals, guitar, piano and other.
- **Limit to know:** current models don't reliably separate lead guitar from rhythm guitar. Both usually land in one guitar stem. Splitting them is a research problem, so the plan treats it as a stretch goal.
- Songs are uploaded, processed on a server with a GPU, and the stems sent back. This brings server costs, so with a free app it needs usage limits, or pricing revisited before launch.

## Phase 3: chord lists

- Detect chords from audio with an open-source chord recognition model, run on the backend next to the stem splitter.
- Chord sheets written by other people are usually copyrighted, so showing them needs a licensed source.

## Phase 4: player with lyrics and chords

- Play the user's own music files, with detected chords shown in time.
- Lyrics are copyrighted, so displaying them needs a licensed lyrics provider, which usually costs money.

## Open questions

1. Any look and feel, logo or colours in mind?

## Next steps

1. Scaffold the Flutter app in `app/`, set up for Android.
2. Build the tuner: microphone stream, YIN pitch detection, needle screen.
3. Scaffold the website in `website/` with the pages above, starting with Home and the privacy policy.
4. Settle the look and feel from the mockups before styling the app and site.
