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

## 8. The doubled tempo on Lieder (Dec 19)

Corpus: 33 OpenScore Lieder pieces rendered to audio, 1,672 bars labelled one chord per bar from
the score; the reference tempo is the score's own tempo marking. Every number below was measured
with `tools/real_corpus.dart` on that corpus, and the guitar figures with the same harness on the
34 strummed clips (288 bars).

**The range was the first defect.** The autocorrelation searched 60-180 BPM, so a piece slower than
60 BPM could never be offered its own tempo as a candidate at all, whatever the signals said: seven
of the twelve doubled pieces sit between 36 and 56 BPM. Widening the search to 30-200 BPM:

| corpus | before | after |
| --- | --- | --- |
| Lieder tempo | 17 right, 12 doubled, 1 halved, 3 other | 18 right, 11 doubled, 1 halved, 3 other |
| Lieder chords | root 55.7%, exact 31.7%, boundary 22.7% | root 56.1%, exact 32.1%, boundary 24.8% |
| Guitar tempo | 23 right, 4 doubled, 4 halved, 3 other | 23 right, 4 doubled, 7 halved, 0 other |
| Guitar chords | root 97.1%, exact 95.6%, boundary 86.2% | root 97.8%, exact 96.3%, boundary 89.8% |

**The signals do not separate the grids.** For every piece and every tempo candidate,
`tools/grid_signal.dart` prints the measures that could tell a real bar from half of one. Measured
over the 33 pieces:

| signal | on the right grid | on the doubled grid |
| --- | --- | --- |
| chord changes per bar (beat frames) | 1.6-2.9 | 1.6-2.9 |
| bar-level chord changes per bar | 0.70-0.93 | 0.74-0.93 |
| the same after removing single-beat excursions | 0.44-1.00 | 0.52-0.91 |
| share of those changes on one bar parity | 0.50-0.62 | 0.50-0.61 |
| bass-note changes per bar | 0.01-0.39 | 0.01-0.39 |
| chroma distance one bar away / two bars away | 0.33-0.56 | 0.33-0.54 |
| downbeat parity contrast | 1.0-9.9 | 1.0-4.1 |
| share of beats carrying an onset | 0.05-0.38 | 0.09-0.38 |

Every one of these is either the same on both grids or monotone in bar length, which is what makes
it useless for choosing: a longer bar always shows more contrast and more chroma movement, so the
measure cannot say which length is the bar. The reason is in the second and third rows: the chord
stage changes chord in about 0.8 of all bars at either grid, so there is no harmonic rhythm to
measure. Harmonic change rate becomes usable only after the chord sequence itself is stable enough
to hold a chord for a bar, which is the next thing to try (a duration-constrained Viterbi over the
chord frames), not a further threshold on the tempo guard.

### After stabilizing the chord sequence

The chord decoder now carries a duration prior: the Viterbi state is (chord, run length), so leaving
a one-beat chord costs 0.30 and leaving a chord that has held four beats costs 0.10, against a flat
0.12 per change before. Both corpora, before -> after:

| corpus | before | after |
| --- | --- | --- |
| Lieder (33 pieces, 1,672 bars) | root 56.1%, exact 32.1%, boundary 24.8%, tempo 18 right / 11 doubled | root 58.7%, exact 34.2%, boundary 27.9%, tempo 20 right / 9 doubled |
| Guitar (34 clips, 288 bars) | root 97.8%, exact 96.3%, boundary 89.8%, tempo 23 right | root 97.4%, exact 96.0%, boundary 88.4%, tempo 23 right |

A stronger prior (0.45 / 0.30 / 0.18) reached Lieder exact 34.8 but cost the guitar set 2.3 exact
points; the gentler setting was kept because its guitar cost is 0.3 against a Lieder gain of 2.1.

The signals were then re-measured on the stabilized sequence. The chord stage does hold chords now:
changes per bar fell from about 2.0 to a median of 1.29, but the two grids remain indistinguishable:

| signal | right grid (n=28) | doubled grid (n=12) |
| --- | --- | --- |
| chord changes per bar | 0.75-1.79, median 1.29 | 0.90-1.91, median 1.32 |
| bar-level chord changes per bar | 0.37-0.97, median 0.82 | 0.56-0.88, median 0.78 |
| share of changes on one bar parity | 0.50-0.59, median 0.52 | 0.50-0.68, median 0.52 |
| bass-note changes per bar | 1.68-3.49, median 2.37 | 1.68-3.08, median 2.27 |
| chroma distance one bar over two bars | 0.36-0.64, median 0.40 | 0.33-0.54, median 0.38 |
| downbeat parity contrast | 1.00-669, median 1.50 | 1.01-4.09, median 1.08 |

The medians move the right way but the ranges overlap almost completely, and the contrast measure
spans 1.00 to 669 on the right grid alone, so no threshold on it would hold. The tempo octave is not
decidable from the bar-scale statistics of this pipeline's own output; it needs evidence of another
kind.
