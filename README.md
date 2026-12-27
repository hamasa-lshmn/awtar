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

* **Analyse a recording (`AnalyseScreen`)** — decode audio locally on the phone (`MediaCodec` with dynamic format/HE-AAC handling + anti-aliased resampling to 22.05 kHz mono), track beats, bars, chords, key/maqam candidates, and single-line tab in a background Dart Isolate, and persist recent songs locally.
* **The song notebook (`SongScreen`)** — a lead-sheet layout with bar-by-bar chords, six-line tab staff, confidence underlines (solid / dashed / dotted — never colour alone), practice loop with pitch-preserving tempo control (`0.6×–1.0×`), capo transposition (`0..7` with automatic easiest-capo suggestion), key/maqam override, and full custom chord correction (`12 roots × 9 qualities`).
* **Chromatic & multi-instrument tuner (`TunerScreen`)** — McLeod NSDF pitch detector (`38–1100 Hz`) with sub-sample parabolic interpolation and open-string presets for standard Guitar, Drop D, 4-string Bass (`E1 = 41.2 Hz`), and Arabic Oud (`C2 = 65.4 Hz`).
* **Score to tab (`TabScreen`)** — converts MusicXML (`.musicxml` / `.xml`), compressed `.mxl` (`META-INF/container.xml`), and Standard MIDI (`.mid`) into playable tablature for Guitar, Drop D, Bass, or Oud, with one-tap clipboard export.
* **Ear training (`EarScreen`)** — five progressive levels (note on the neck, ascending intervals, triad quality, diatonic degree, and microtonal Arabic maqamat with true quarter-tones via fractional-delay allpass Karplus-Strong synthesis).
* **Band parts & export (`BandScreen`)** — per-instrument part sheets (flute, piano, rhythm guitar with envelope strokes, and vocal range selector) wired to both user recordings and demo charts, exportable as PNG cards or multi-page PDF.
* **Maqamat & scales reference (`ReferenceScreen`)** — interactive Arabic maqamat (with exact cents offsets and true tonics) and Western modes on a live multi-tuning fretboard.

![The song screen: a printed sheet on warm paper, chord symbols in a book face, six-line tab staff per bar, a pencil playhead and a hand-drawn circle around the chord being played](docs/screenshot.png)

## How it works

The pure-Dart DSP pipeline in `flutter_app/lib/analysis/` and `flutter_app/lib/audio/`:

1. **Decode** on Android via `MediaCodec` (`AudioDecoder.kt`), streaming chunks with anti-aliased low-pass resampling to 22.05 kHz mono.
2. **Beats and tempo** — spectral-flux onset envelope, autocorrelation tempo estimate with a log-normal prior around 110 BPM, dynamic-programming beat tracker snapped to onset peaks, and 4/4 downbeat phase alignment.
3. **Full & bass chroma** — FFT harmonic salience folded to 12 pitch classes, paired with a low-register bass chroma (`≤ 261.6 Hz`, `E1–C4`) to disambiguate slash chords and inversions.
4. **Chords** — template matching smoothed with a Viterbi pass; bar confidence combines template margin (best vs. second-best chord) with within-bar frame agreement.
5. **Key and sections** — Krumhansl-style profiles for key/maqam candidates and 4-bar phrase cosine self-similarity clustering (`A, B, A, C…`) for structural sections.
6. **Single-line melody transcription** — pure-Dart Harmonic Product Spectrum (HPS) monophonic pitch tracker (`melody.dart`, no TFLite/cloud dependency) + dynamic-programming fretboard tab assignment (`tab.dart`).
7. **Synthesis** — all guitar strums, reference tones, and quarter-tone maqam degrees are synthesised in Dart (`ChordSynth`) using harmonic plucks and Jaffe-Smith 1st-order allpass fractional-delay Karplus-Strong.

**Stack:** Flutter and Dart (`audioplayers`, `record`, `xml`). Typefaces: Amiri, IBM Plex Sans Arabic, and JetBrains Mono (bundled with their SIL Open Font License 1.1 notices). Zero network calls at runtime.

**Builds:** every push and PR runs `flutter analyze --no-fatal-infos`, renders the public-domain MusicXML corpus, verifies `tools/make_demo_analysis.dart --check`, and runs `flutter test`; pushes to `main` build and sign both release APKs (`arm64` and `universal`) with signature verification.

## Limits, stated plainly

* Chords are read from the recording: distortion, drums and vocals lower accuracy. The interface shows the confidence rather than hiding it.
* Audio-to-tab uses monophonic HPS note detection — intended for single-line riffs/melodies, and automatically suppressed on strummed polyphonic mixes.
* The band parts are playable suggestions derived from the chord chart and top line, not stem-separated transcriptions.
* **Chord accuracy, measured, not claimed.** Six-case synthetic corpus (`flutter_app/test/corpus_test.dart`):

  | Case | Root | Maj/min | Exact | Bars | BPM |
  | --- | --- | --- | --- | --- | --- |
  | clean_acoustic | 100% | 100% | 100% | 8/8 | 92/92 |
  | full_band | 100% | 100% | 100% | 8/8 | 103/104 |
  | minor_key | 100% | 100% | 100% | 8/8 | 89/88 |
  | slow_harmony | 100% | 100% | 100% | 8/8 | 76/76 |
  | sevenths | 100% | 100% | 25% | 8/8 | 112/112 |
  | maqam_flavour | 100% | 100% | 100% | 8/8 | 83/84 |
  | **mean** | **100%** | **100%** | **88%** | **8/8** | |

  Root and major/minor quality reach 100% across all six synthetic cases, bar boundaries 100%, and tempo within 1 BPM; exact 7th-extension labelling on `sevenths` is 25% (triad templates outscore 4-note 7th templates on three of the four 7th chords).

## Repository layout

| Path | What it is |
| --- | --- |
| `flutter_app/` | The Android app. `lib/screens/song_screen.dart` is the sheet, `lib/arrange/` the arrangement model, `lib/models/` the analysis and envelope models, `branding/` the icon and splash assets. |
| `js/`, `css/`, `index.html` | The earlier browser prototype: the full analysis pipeline in JavaScript, a tuner, sheet-to-tab and a maqam reference. The reference implementation the Dart port follows. |
| `.github/workflows/` | The Flutter build (signed APKs, rolling release) and the web prototype's build. |
| `docs/` | Screenshots and the icon. |

## Licence

MIT.
