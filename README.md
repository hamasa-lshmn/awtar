# أوتار · Awtar

### [⬇ Download the Android app (APK, 16.5 MB)](https://github.com/hamasa-lshmn/awtar/releases/download/latest/awtar-arm64-release.apk)

[`awtar.apk`](awtar.apk) in the repository root is the newest signed build, straight from the file list.

Signed release build, Android 8+, arm64. Open the file on the phone and allow "install unknown apps"
for the app you downloaded it with. It is signed with Awtar's own release key, so a later build can
update over it without uninstalling.

A debug build is attached to the same release as `awtar-arm64-debug.apk` for testing — Android will
warn about that one. Every push to `main` replaces both files behind the `latest` link.

![The song screen: a printed sheet on warm paper, chord symbols in a book face, six-line tab staff per bar, a pencil playhead and a hand-drawn circle around the chord being played](docs/screenshot.png)

Awtar is a guitar workbench that reads like a musician's notebook: paper, ink, and one pencil red.
It analyses a recording, charts the chords, and prints the tab.

## What it does today

* **The song screen** — a lead-sheet layout: one column per bar, the chord symbol set in a book face,
  and a six-line tab staff carrying that chord's voicing as fret numbers on the lines.
* **Confidence you can see** — every chord's certainty is printed as the chord's underline: solid for
  sure, dashed for medium, dotted for guessing. Confidence is never colour alone.
* **Playback that moves the page** — the playhead is a pencil line, the chord being played is circled
  by hand, the string the strum is on lights in the tab, and the beat lifts the whole sheet.
* **Launch** — six strings draw and tune themselves with synthesised plucks at their open pitches,
  the title writes itself, then the sheet opens.

Not in this build yet: analysing your own audio, sheet-to-tab, the tuner, the maqam reference, and
the band arrangement screen. The arrangement *model* exists and is tested; it has no UI yet.

## How it works

**Pipeline (as built in the earlier web prototype, being ported to Dart):**

1. **Decode** the audio and resample to 22.05 kHz mono.
2. **Beats and tempo** first, because everything else is placed on bars: a spectral-flux onset
   envelope, an autocorrelation tempo estimate with a log-normal prior around 110 BPM, then a
   dynamic-programming beat tracker whose beats snap to onset peaks. Downbeat phase is chosen by
   onset energy in 4/4.
3. **Chroma** per frame — a harmonic pitch-class profile: an FFT, harmonic salience per pitch, folded
   to twelve bins.
4. **Chords** by template matching against a harmonic model of each chord (root, third, fifth and
   seventh with their expected overtones), smoothed with a Viterbi pass so it does not flicker.
   Confidence comes from the gap between the best and second-best template plus how much of the bar
   agrees.
5. **Key and sections** from the same chroma: Krumhansl-style profiles for key, beat-synchronous
   self-similarity and a novelty curve for sections.
6. **Transcription** (audio → notes) with Spotify's Basic Pitch on TensorFlow Lite, then **tab
   assignment**: each note to a string and fret, preferring a small fret span, open strings where they
   sound right, and the chosen tuning (standard, drop D, bass, Arabic oud).
7. **Arrangement** — the analysed chart becomes a suggested part per instrument: rhythm voicings with
   a capo suggestion, bass roots with walking approaches, keyboard pads above the guitar's register,
   oud inside its range, a 4/4 percussion pattern, and vocal sections. Every part is labelled a
   suggestion, and a part that depends on a melody says so when the melody is not known.

**Computed on the device:** the interface, the animation, the fretboard, the arrangement logic, and
the audio playback. **Precomputed:** the demo clip's analysis (chords, beats, sections, loudness and
brightness envelopes) is generated offline and shipped as an asset, so the screen animates real data
on the first frame instead of waiting on on-device analysis. Live analysis is the next stage and will
replace the asset behind the same model.

**Stack:** Flutter and Dart. The sheet, the strings and the fretboard are `CustomPainter`s drawing on
one canvas; the type is Amiri (Arabic book face), IBM Plex Sans Arabic and JetBrains Mono for tab.
Audio playback is `audioplayers`; the launch plucks are synthesised in Dart as WAV bytes rather than
shipped as clips. No network calls at runtime.

**Builds:** every push to `main` runs GitHub Actions (`flutter analyze`, `flutter test`,
`flutter build apk --debug --target-platform android-arm64`), uploads the APK as a workflow artifact,
and attaches it to the rolling `latest` prerelease — the download link at the top of this page. The
same workflow also builds a web bundle, which exists only so the interface can be recorded on a
machine without an Android device.

## Tests

`flutter test` covers the arrangement model (15 tests): bass roots match every chord, bass approach
notes move by a step into the next root, keyboard stays above the guitar, guitar voicings are real
playable shapes, the capo suggestion never makes the shapes harder, oud stays in range, percussion
has a kick on every downbeat, and every part that needs a melody admits when it does not have one.

## Limits, stated plainly

* Chords are read from the recording, so distortion, drums and vocals lower accuracy; the interface
  shows the confidence rather than hiding it.
* Audio-to-tab goes through note detection: good on clean guitar, weak on a full mix.
* The arrangement parts are musically valid but still generic patterns, not a transcription of the
  original arrangement.
* The frame rate has been measured in a headless browser, not on a phone. No device number is claimed.

## Repository layout

| Path | What it is |
| --- | --- |
| `flutter_app/` | The Android app (Flutter). `lib/screens/song_screen.dart` is the sheet, `lib/arrange/` the arrangement model, `lib/models/` the analysis and envelope models. |
| `js/`, `css/`, `index.html` | The earlier browser prototype: the full analysis pipeline in JavaScript, a tuner, sheet-to-tab and a maqam reference. Kept as the reference implementation the Dart port follows. |
| `.github/workflows/` | The Flutter build and the web prototype's build. |
| `docs/` | Screenshots. |

## Licence

MIT.
