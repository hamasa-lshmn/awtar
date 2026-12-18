# أوتار · Awtar

A guitar workbench for Android: it listens to a recording, charts the chords, and prints the tab on a sheet that looks like paper and ink.

## Download

| Build | Size | Use it if |
| --- | --- | --- |
| [**awtar-arm64-release.apk**](https://github.com/hamasa-lshmn/awtar/releases/download/latest/awtar-arm64-release.apk) | 16.5 MB | **Start here.** Almost every phone made since 2017 is arm64. |
| [awtar-universal-release.apk](https://github.com/hamasa-lshmn/awtar/releases/download/latest/awtar-universal-release.apk) | 44.6 MB | Only if the arm64 build refuses to install. It carries all three ABIs. |

Both are release builds signed with Awtar's own key, so a newer version installs over an older one without uninstalling. Every push to `main` replaces the files behind those links; older versions stay on the [releases page](https://github.com/hamasa-lshmn/awtar/releases).

A debug build is also attached to the latest release as `awtar-arm64-debug.apk` (81 MB) if you want to test something specific. Android will warn about that one.

## Requirements

Android 8.0 (API 26) or newer. No account, no sign-in, no network connection needed.

## Install

1. Download the arm64 APK on the phone.
2. Open it from the notification or the Files app. Android will say the app cannot be installed from this source — tap **Settings**, then allow **Install unknown apps** for the app you downloaded it with (Chrome, Files, Drive…). This is the normal prompt for any app that did not come from the Play Store.
3. Tap **Install**, then **Open**.
4. The app asks for the microphone only when you start listening to a song. It uses it to hear the guitar, never in the background. You can deny it and still use everything that plays the bundled demo.

## What it does

* **The song screen** — a lead-sheet layout: one column per bar, the chord symbol set in a book face, and a six-line tab staff carrying that chord's voicing as fret numbers on the lines.
* **Confidence you can see** — each chord's certainty is printed as the chord's underline: solid for sure, dashed for medium, dotted for guessing. Never colour alone.
* **Playback that moves the page** — the playhead is a pencil line, the chord being played is circled by hand, the string the strum is on lights in the tab, and the beat lifts the whole sheet.
* **Launch** — six strings draw and tune themselves with synthesised plucks at their open pitches, the title writes itself, then the sheet opens.

Not in this build yet: analysing your own audio, sheet-to-tab, the tuner, the maqam reference, and the arrangement screen. The arrangement model exists and is tested; it has no UI yet.

![The song screen: a printed sheet on warm paper, chord symbols in a book face, six-line tab staff per bar, a pencil playhead and a hand-drawn circle around the chord being played](docs/screenshot.png)

## How it works

The pipeline, as built in the earlier web prototype and being ported to Dart:

1. **Decode** the audio, resample to 22.05 kHz mono.
2. **Beats and tempo** first, because everything else is placed on bars: a spectral-flux onset envelope, an autocorrelation tempo estimate with a log-normal prior around 110 BPM, then a dynamic-programming beat tracker whose beats snap to onset peaks. Downbeat phase from onset energy in 4/4.
3. **Chroma** per frame: an FFT, harmonic salience per pitch, folded to twelve bins.
4. **Chords** by template matching against a harmonic model of each chord, smoothed with a Viterbi pass so it does not flicker. Confidence is the gap between the best and second-best template plus how much of the bar agrees.
5. **Key and sections** from the same chroma: Krumhansl-style profiles for key, beat-synchronous self-similarity and a novelty curve for sections.
6. **Transcription** with Spotify's Basic Pitch on TensorFlow Lite, then **tab assignment**: each note to a string and fret, preferring a small fret span and open strings, in the chosen tuning.
7. **Arrangement** — the chart becomes a suggested part per instrument: rhythm voicings with a capo suggestion, bass roots with walking approaches, keyboard pads above the guitar's register, oud inside its range, a 4/4 percussion pattern, vocal sections. Every part is labelled a suggestion, and a part that needs a melody says so when the melody is unknown.

**On the device:** the interface, the animation, the fretboard, the arrangement logic, playback.
**Precomputed:** the demo clip's analysis is generated offline and shipped as an asset, so the screen animates real data on the first frame instead of waiting on analysis. Live analysis is the next stage.

**Stack:** Flutter and Dart. The sheet, the strings and the fretboard are `CustomPainter`s on one canvas. Type is Amiri, IBM Plex Sans Arabic and JetBrains Mono. Playback is `audioplayers`; the launch plucks are synthesised in Dart as WAV bytes, not shipped clips. No network calls at runtime.

**Builds:** every push to `main` runs `flutter analyze`, `flutter test`, builds a debug APK, then builds and signs both release APKs (arm64 and universal) with the app's key, verifies the signature, and attaches them to the rolling `latest` release. The same workflow builds a web bundle used only to record the interface on a machine without an Android device.

## Tests

`flutter test` covers the arrangement model (15 tests): bass roots match every chord, bass approach notes move by a step into the next root, keyboard stays above the guitar, guitar voicings are real playable shapes, the capo suggestion never makes the shapes harder, oud stays in range, percussion has a kick on every downbeat, and every part that needs a melody admits when it does not have one.

## Limits, stated plainly

* Chords are read from the recording: distortion, drums and vocals lower accuracy. The interface shows the confidence rather than hiding it.
* Audio-to-tab goes through note detection — good on clean guitar, weak on a full mix.
* The arrangement parts are musically valid but still generic patterns, not a transcription of the original arrangement.
* The frame rate has been measured in a headless browser, not on a phone. No device number is claimed.
* **Chord accuracy, measured, not claimed.** Six-case corpus (`tools/corpus.py`, exact ground truth
  because each case is synthesised): clean acoustic, full band with drums and bass, minor key, slow
  harmonic rhythm, sevenths, and a hijaz-flavoured progression. Measured with `dart run tools/measure.dart`:

  | Case | Root | Maj/min | Exact | Bars | BPM |
  | --- | --- | --- | --- | --- | --- |
  | clean_acoustic | 100% | 100% | 100% | 8/8 | 92/92 |
  | full_band | 100% | 100% | 100% | 8/8 | 103/104 |
  | minor_key | 100% | 100% | 100% | 8/8 | 89/88 |
  | slow_harmony | 100% | 100% | 100% | 8/8 | 76/76 |
  | sevenths | 75% | 75% | 75% | 8/8 | 112/112 |
  | maqam_flavour | 100% | 100% | 100% | 8/8 | 83/84 |
  | **mean** | **96%** | **96%** | **96%** | **8/8** | |

  Bar boundaries 100% and tempo within 1 BPM on every case. The corpus is synthesised, so the ground
  truth is exact but the material is controlled rather than commercial: it proves the machinery, not
  the product. Real recordings with confirmed charts are the next measurement. The one weak case is
  the sevenths progression, where E7 is read as Dm — the seventh of the chord beating its root.

## Repository layout

| Path | What it is |
| --- | --- |
| `flutter_app/` | The Android app. `lib/screens/song_screen.dart` is the sheet, `lib/arrange/` the arrangement model, `lib/models/` the analysis and envelope models, `branding/` the icon and splash assets. |
| `js/`, `css/`, `index.html` | The earlier browser prototype: the full analysis pipeline in JavaScript, a tuner, sheet-to-tab and a maqam reference. The reference implementation the Dart port follows. |
| `.github/workflows/` | The Flutter build (signed APKs, rolling release) and the web prototype's build. |
| `docs/` | Screenshots and the icon. |

## Licence

MIT.
