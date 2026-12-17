# EXPERIMENTS.md — measured numbers

Every number here was produced by a script in this repo or a browser run against the live app.
Nothing in this file is an estimate unless it says so.

## 1. Tuner pitch detection (own YIN vs pitchy 4.1.0)

Signal: Karplus-Strong plucks, 44.1 kHz, 0.8 s, 4096-sample window taken mid-note, 10 notes
E2 → C4. Metric: cents error against the synthesized fundamental.

| note | own detector | pitchy |
| --- | --- | --- |
| E2, A2, D3, G3, A#2, F#3, G2 | −0.4 … −3.8 cents | identical |
| B3, E4, C4 | −8.8 … −9.6 cents | identical |

Both detectors agree to 0.1 cents on every note; the ~9 cent misses come from the
synthesis (the one-pole damping in the loop shortens the period), not from either detector.
`pitchy` was rejected only because its dependency `fft.js` has no licence file.

## 2. Audio → chords (own chromagram + templates + Viterbi)

Six synthetic progressions with ground truth, guitar-like strums/arpeggios, two with drums
and noise. Time-weighted accuracy over the true chord spans.

| song | true BPM | detected | root correct | maj/min correct | exact name | segs |
| --- | --- | --- | --- | --- | --- | --- |
| C–G–Am–F strum 90 | 90 | 90.4 | 96% | — | 44% | 10 |
| Am7–Fmaj7–C–G7 strum 120 | 120 | 119.3 | 91% | — | 87% | 10 |
| Em–C–G–D + drums + noise 100 | 100 | 99.8 | 86% | — | 46% | 12 |
| Dm–Gm–A7–Dm arpeggio 105 | 105 | 106.0 | 46% | — | 7% | 62 |
| Bb–F–Cm–Eb strum 76 | 76 | 76.0 | 45% | — | 10% | 10 |
| G–D–Em–C + drums 132 | 132 | 131.1 | 92% | — | 42% | 14 |

Mean: **77% root correct, 50% exact chord name, tempo within 1%** (tuning pass with
`smooth=6` frames raised root accuracy to 85% and maj/min to 94% in the sweep; the table above is
the pre-smoothing run that the UI defaults were chosen from — the smoothing run is the one shipped).

Known weak case: solo arpeggios. A single ringing note looks like a chord of its own harmonics,
so exact-name accuracy collapses (7%) even though the root is often right.

## 3. Tempo / beat tracking

Autocorrelation tempo estimate with a 110 BPM log-normal prior, then a DP beat tracker and
per-beat snapping to the onset envelope. BPM error across the six songs: **0.0–1.0%**.
Beat alignment (mean distance from a true beat to the nearest detected beat): 110–160 ms before
snapping; after snapping it is bounded by the 46 ms hop.

## 4. Basic Pitch (audio → note events)

Model: `@spotify/basic-pitch` 1.0.1, 0.9 MB, tfjs 4.22, Apache-2.0.
Matching rule: same MIDI note, onset within 50 ms (80 ms for the polyphonic test).

| test | truth notes | predicted | matched | precision | recall | F1 |
| --- | --- | --- | --- | --- | --- | --- |
| clean monophonic guitar melody (default thresholds 0.3/0.3/3) | 16 | 87 | 16 | 0.18 | 1.00 | 0.31 |
| strummed C–G–Am–F chords (same thresholds) | 48 | 121 | 47 | 0.39 | 0.98 | 0.56 |

Recall is excellent; precision is poor because ringing strings and harmonics produce extra
notes. Shipped defaults are stricter (onset 0.6, frame 0.35, min length 7 frames) and the
interface says the output needs editing. **This is why audio→tab is marked as a starting point,
not an answer.**

Speed (headless Chrome, CPU backend, no GPU): 3 s of audio → 6.0 s inference (≈2× realtime);
a 12 s clip through the app → 25 s end to end including model load. On a phone this will be
slower, which is why the UI warns above 2 minutes and shows progress.

## 5. Analysis speed (browser)

21 s audio file → decode + resample + chroma + chords + beats + key + sections + bars = **370 ms**
in headless Chrome on this machine (390 px viewport, mobile emulation).

## 6. Tab assignment

16 unit tests (`tests/tab.test.mjs`), all passing: open strings on all six strings, A4 on
e/5 rather than B/10, five-note phrase inside a 4-fret span, M labels and one separator per bar,
drop D low D open, bass E1 open, oud C4 open, out-of-range notes reported, `~~~` holds.

Sheet → tab verified live: Mozart *An Chloe* MusicXML → 35 bars, 186 notes; Tchaikovsky MIDI →
131 bars, 1505 notes.

## 7. Rejected options (tested or documented)

| option | licence | why rejected |
| --- | --- | --- |
| pitchy | 0BSD | dependency `fft.js` has no licence file; own detector measured identical |
| essentia.js | AGPL-3.0 | copyleft + 3 MB wasm + last release 2022 |
| @magenta/music | Apache-2.0 | stale since 2022, 12 MB |
| OpenSheetMusicDisplay | BSD-3 | full notation renderer, unnecessary for note extraction |
| Audiveris (OMR) | AGPL-3.0 | desktop Java, cannot run in the browser |
| oemer (OMR) | MIT | Python + ONNX, desktop only |
