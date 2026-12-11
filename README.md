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

Goal: a look that feels made by hand for guitar players, not a generic app template.

### Direction A: Pedalboard

The app feels like real stage gear.

- **Screens as hardware:** features are guitar pedals on a pedalboard, with enamel colours, knobs, a footswitch and an LED that lights when a pedal is on. The bottom bar is a row of mini pedals.
- **Stamped labels:** small caps in Space Mono, like the printing on a pedal or amp. Headings in Bricolage Grotesque, which has more character than the usual app fonts.
- **Colours:** stage black #141210, cream #F4EDE1, Pip mustard #F2B544, in-tune mint #7FD1B9, off-tune tomato #EE6A4D, plus darker enamel reds, golds and plums for pedals that aren't live yet.
- **Tuner screen:** a 3D guitar headstock with six real tuning pegs you tap to pick a string, an LED strip meter instead of a needle, a big note with the cents readout, and Pip reacting underneath.
- **Website:** the same pedalboard language, a hero with a 3D guitar render and Pip, the roadmap shown as a taped setlist, and an "Ask Pip" support section.

### Direction B: Liner Notes

The app feels like a printed album sleeve or gig zine.

- **Print look:** warm paper, two riso inks (blue #3255A4 and fluoro pink #FF48B0), halftone dots, a slight off-register pink shadow on headlines, yellow tape labels.
- **Type:** Big Shoulders Display, a tall condensed headline font, with Instrument Sans for text.
- **Tuner screen:** a huge printed note, a ruler-style scale with a pointer, and a guitar neck where you tap a string; the string you're tuning vibrates in pink.
- **Home and website:** features are a numbered track list (Side A), the roadmap reads like liner notes.
- **Mascot: Twang,** a tuning fork. Prongs droop when flat, stiffen when sharp, and ring out in pink when a string is true.
- **3D guitars:** toon-shaded in Blender (ink outlines with Freestyle or an outline modifier, flat two-ink colours, halftone shading), so renders look printed and match the 2D screens.

Both directions are on the mockup canvas side by side. One gets picked, or parts of each get mixed.

### Mascot for direction A: Pip

A living guitar pick with tuning-peg ears. Cheerful, a little dramatic, always on your side.

- **Moods:** calm (listening), worried (flat, sinks down), startled (sharp, stretches up), thrilled (in tune, jumps).
- **Where Pip appears:** the tuner (live reactions), home (greeting and next step), waiting screens (strums a tiny guitar while songs split), empty screens (holds a sign), and wins (all six strings in tune).

### What the mockups are, honestly

The mockups draw Pip and the headstock as flat browser graphics to show layout, size and behaviour. They are stand-ins. The real 3D mascot and guitars have to be modelled in Blender by you or a 3D artist, from the spec below.

## Blender asset spec

### Pip (mascot for direction A)

- **Shape:** a guitar pick body, rounded triangle pointing down, about 1.1 times taller than wide, with two chrome tuning-peg ears on short stalks.
- **Material:** soft clay or vinyl-toy look, mustard #F2B544 with a warm darker edge, a soft highlight top left, blush on the cheeks. Eyes are simple white with dark pupils so they read at small sizes.
- **Rig:** body squash and stretch, eyes (look direction, blink), brows, mouth shapes (smile, open grin, worried wobble, "o"), and small arms for waving and strumming.
- **Animations:** idle loop, flat (sink and worry), sharp (stretch and startle), in tune (jump and cheer), wave hello, strum while waiting, hold a sign.
- **Delivery:** one GLB per animation set, under about 15,000 triangles, textures at 1024 px or less. Also render a transparent PNG turnaround and each mood still for the website and store listing.

### Twang (mascot for direction B)

- **Shape:** a tuning fork, two prongs on a round head with the face, a short stem underneath.
- **Material:** toon shading in riso blue with a pink offset shadow and halftone dots, ink outline.
- **Rig and animations:** prongs bend in and out (flat, sharp), vibrate when ringing, eyes and mouth shapes as for Pip. Same delivery limits as Pip.

### Guitars

- **Headstock (tuner screen):** a 3+3 headstock with six separate tuning pegs as their own objects so each can light up and turn. Rosewood or maple face, cream binding, the parchord logo inlaid. Under about 20,000 triangles.
- **Hero guitar (website, store):** a full electric guitar in parchord colours, rendered as high-resolution stills and a short turntable video. This one can be high detail because it isn't drawn live in the app.

### How 3D ships in the Flutter app

- **Real-time 3D:** `flutter_scene` (renders glTF/GLB with lighting and animation, built on Flutter GPU) for the headstock and Pip. Fallback if it is unstable on some phones: `model_viewer_plus`, which shows GLB files in a web view.
- **Lighter option for Pip:** pre-render Pip's animations from Blender as image sequences, or rebuild them in Rive (`rive` package) from the renders. This is smoother on cheap Android phones and keeps the app small.
- **Recommendation:** live 3D for the headstock, where turning pegs is the point, and pre-rendered or Rive animation for Pip.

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
