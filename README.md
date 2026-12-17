# أوتار — Awtar

A free, browser-only guitar workbench: tune by microphone, turn a recording into chords
with a tempo and a bar grid, turn a sheet (MusicXML/MIDI) or a clean recording into tab,
and look up maqamat on the fretboard.

Everything runs on the device. No accounts, no uploads, no server.

**Live:** https://hamasa-lshmn.github.io/awtar/

## What it does

| Station | What it does | Honest limit |
| --- | --- | --- |
| دوزان / Tuner | Microphone pitch detection (own YIN implementation), note, octave, cents, nearest open string for the chosen tuning | One string at a time, quiet room. Full chords and room noise confuse it. |
| تحليل / Analyse | Audio file or microphone recording → tempo, bar grid, chord per bar with a confidence strip, key/scale, sections, closest maqam | Chords are read from the recording. Distortion, drums and vocals lower accuracy. Every chord shows its confidence. |
| تاب / Tab | MusicXML (.xml/.musicxml/.mxl) and MIDI in, or the analysed audio; output is six-line band-style tab (e B G D A E, numbers on lines, `~~~` for held, `|` per bar, `M1` labels) | Sheet → tab is exact. Audio → tab goes through note detection and is much weaker on a full mix. Images/PDFs of sheet music are **not** supported: no free, dependable OMR route exists in the browser. |
| مقامات / Maqamat | 16 maqamat with Arabic + English names, scale degrees in cents, and the notes on the fretboard of the chosen instrument | Fretted instruments cannot play quarter tones exactly; the map shows the nearest fret. |
| مكتبتي / Library | Songs you analysed, stored in IndexedDB on this device only | Clearing site data clears the library. |
| إعدادات / Settings | Language, instrument (standard / drop D / oud / bass), reference pitch 432/440/442, reduced motion, light theme | — |

## Instruments

* Guitar, standard: E2 A2 D3 G3 B3 E4
* Guitar, drop D: D2 A2 D3 G3 B3 E4
* Bass, 4 strings: E1 A1 D2 G2
* Oud, Arabic tuning: C2 F2 A2 D3 G3 C4

## Libraries and licences

| Piece | Licence | Notes |
| --- | --- | --- |
| Own DSP (`js/dsp/*`) | MIT (this repo) | FFT, harmonic pitch-class profile, chord templates + Viterbi, onset/tempo/beat tracking, key profiles, section novelty, YIN pitch detection, tab assignment |
| [Basic Pitch](https://github.com/spotify/basic-pitch) (`@spotify/basic-pitch` 1.0.1) | Apache-2.0 | Audio → note events, runs in the browser on TensorFlow.js |
| [TensorFlow.js](https://github.com/tensorflow/tfjs) 4.22.0 | Apache-2.0 | Backend for Basic Pitch |
| [@tonejs/midi](https://github.com/Tonejs/Midi) 2.0.28 | MIT | MIDI parsing |
| [MaqamWorld](https://www.maqamworld.com/) | reference data, cited per maqam | Scale degrees taken from each page's own note frequencies |
| Reem Kufi, IBM Plex Sans Arabic, JetBrains Mono, Space Grotesk | SIL Open Font License 1.1 | self-hosted in `fonts/` |

Rejected after testing: `pitchy` (0BSD, maintained, accurate — but its only dependency
`fft.js` ships without a licence file, so the app uses an own YIN detector that measured
the same accuracy), `essentia.js` (AGPL-3.0, 3 MB wasm), `@magenta/music` (stale since 2022,
12 MB), OpenSheetMusicDisplay (BSD-3 but a full notation renderer, unnecessary here),
Audiveris (AGPL, desktop Java) and oemer (MIT but Python/desktop) for OMR.

## Measured accuracy

Synthetic ground-truth benchmarks live in `bench/`. Numbers and method: `EXPERIMENTS.md`.

## Run locally

```
python3 -m http.server 8000
# open http://127.0.0.1:8000
```

No build step. The note-detection model (`model/`) and its JS bundle (`js/lib/audio-notes.bundle.js`)
are committed so the app works offline after the first load.

## Privacy

No analytics, no cookies, no network calls after the page loads. The microphone is only opened
when you press the tuner or record button, and audio never leaves the device.
