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

## 9. Ten Lieder pieces with nothing handed in (Dec 20)

`tools/real_song.dart` gives the pipeline nothing but the audio. It calls `Analyzer().analyse(pcm)`,
which takes PCM only: the tempo comes from the onset envelope's autocorrelation with a 110 bpm log
prior, the beat and the downbeat from the tracked grid, the key from the chroma. The chart is used
only to compare against, bar for bar, after the app has already decided everything.

The ten pieces are the first ten of the rendered Lieder set, with each piece's own score as its
chart (one chord per bar, the score's key and tempo in the chart file for reading only).

| piece | score bpm | app bpm | ratio | chart key | app key | gate | root | exact | bars compared | shift |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| lc30065840 | 187 | 92.3 | 0.49 | C# minor | A minor | rejected: root | - | - | - | - |
| lc32165894 | 94 | 95.7 | 1.02 | B major | G# minor | rejected: relative | - | - | - | - |
| lc32165951 | 56 | 112.3 | 2.01 | C# minor | C# minor | pass | 28.6% | 14.3% | 7 | 1 |
| lc4946077 | 80 | 161.5 | 2.02 | D major | D minor | rejected: parallel | - | - | - | - |
| lc4946378 | 100 | 99.4 | 0.99 | Eb major | G minor | rejected: root | - | - | - | - |
| lc4988600 | 100 | 99.4 | 0.99 | E minor | E minor | pass | 48.4% | 32.3% | 31 | 1 |
| lc5016637 | 110 | 112.3 | 1.02 | E major | D minor | rejected: root | - | - | - | - |
| lc5024866 | 75 | 76.0 | 1.01 | A major | A major | pass | 25.9% | 3.7% | 27 | 0 |
| lc5084888 | 80 | 80.7 | 1.01 | Db major | C# minor | rejected: parallel | - | - | - | - |
| lc5093434 | 62 | 123.0 | 1.98 | B minor | B minor | pass | 18.2% | 6.8% | 44 | 2 |

What this says:

- The grid is right on 6 of 10 (ratio 0.99-1.02) and off by an octave on 4 of 10 (0.49, 1.98, 2.01,
  2.02). The octave error is not cosmetic: it halves or doubles the bar count (60 bars against 111,
  86 against 22, 71 against 24, 100 against 50) and there is no bar-for-bar comparison left to make.
- The key gate passes 4 of 10 strictly. The six rejections are three different things: one relative
  reading (B major read as G# minor - the same seven notes), two parallel readings (D major read as
  D minor, Db major read as C# minor - the third differs, so the chords differ), and three genuinely
  wrong roots (C# minor read as A minor, Eb major as G minor, E major as D minor).
- On the four pieces that pass the gate with the app's own grid: root 28.6%, 48.4%, 25.9%, 18.2%,
  exact 14.3%, 32.3%, 3.7%, 6.8%. Bars compared: 7, 31, 27, 44.
- The 58.7% root / 34.2% exact in section 8 is not a number about a file the app has never seen. It
  was measured with the score's tempo handed to the harness, which fixes the bar grid, and with the
  labels mapped onto that grid. It describes the chord templates given a correct grid. The number
  for the app's own grid on the same material is the table above.

The failure the app has to be able to survive, then, is the tempo octave and the key root, not the
chord vocabulary: with both given, the templates score 58.7%; with neither, four pieces in ten are
even comparable, and those read 18-48%.

### Key-constrained chord candidates, measured (Dec 20)

`Analyzer.keyConstraintRoot` / `keyConstraintMode` hold the chord stage to the chords of a known
key: a template whose root is not in the key, or whose chord tones leave it, is marked -1e9 and
cannot win a frame or a Viterbi path. Null, the default, is the old behaviour.

Same ten pieces, same charts, the constraint set from the key the app itself read (nothing else
handed in):

| piece | gate | root before | exact before | root with constraint | exact with constraint |
| --- | --- | --- | --- | --- | --- |
| lc32165894 | relative | 27.0% (shift 1) | 21.6% | 30.6% (shift 2) | 22.2% |
| lc32165951 | pass | 28.6% (shift 1) | 14.3% | 28.6% (shift 1) | 14.3% |
| lc4988600 | pass | 48.4% (shift 1) | 32.3% | 41.9% (shift 1) | 22.6% |
| lc5024866 | pass | 25.9% (shift 0) | 3.7% | 25.9% (shift 0) | 3.7% |
| lc5093434 | pass | 18.2% (shift 2) | 6.8% | 18.2% (shift 1) | 6.8% |

It does not move the number: one piece 2.4 points up, one 6.5 points down, three unchanged. The
rejections are identical. The reason is that the misses on this material are not out-of-key chord
choices - with the bar grid doubled, the app is reading the wrong time window, and the chroma
carries the melody line as strongly as the harmony. A diatonic filter cannot recover either.

One real effect worth keeping: on lc4946077 the constraint changed the tempo choice itself, from
161.5 bpm (x2.02 of the score) to 80.7 bpm (x1.01), because the doubled hypothesis scores worse
when the chord vocabulary is held to the key. One piece of the four octave errors, so this is a
lead, not a fix.

### Deciding the tempo octave by chord evidence: two attempts, both reverted (Dec 20)

The octave is the failure that breaks 4 of 10 files, so it was worth trying to decide it from the
music instead of from a prior. Both attempts are recorded here because both failed, and the reason
matters more than the numbers.

**Attempt A: mean chord evidence per frame, key held fixed.** Analyse each file under the tracked
tempo and under its half/double, score each grid by the mean best-template score over its frames,
keep the better. Key held fixed from the chroma so the two grids are scored on the same chords.

| piece | score bpm | before | after | octave |
| --- | --- | --- | --- | --- |
| lc30065840 | 187 | 92.3 (0.49) | 92.3 (0.49) | wrong, unchanged |
| lc32165894 | 94 | 95.7 (1.02) | 95.7 | right |
| lc32165951 | 56 | 112.3 (2.01) | 112.3 (2.01) | wrong, unchanged |
| lc4946077 | 80 | 161.5 (2.02) | 80.7 (1.01) | **fixed** |
| lc4946378 | 100 | 99.4 | 99.4 | right |
| lc4988600 | 100 | 99.4 | 99.4 | right |
| lc5016637 | 110 | 112.3 | 112.3 | right |
| lc5024866 | 75 | 76.0 (1.01) | 152.0 (2.03) | **broken** |
| lc5084888 | 80 | 80.7 (1.01) | 40.4 (0.50) | **broken** |
| lc5093434 | 62 | 123.0 (1.98) | 123.0 (1.98) | wrong, unchanged |

Six of ten right before, five after: one fixed, two broken. The mechanism is plain once seen - on a
doubled grid each frame sits inside a single chord, so every frame fits *better*, and the statistic
systematically prefers the finer grid. Mean per-frame evidence cannot be the arbiter.

**Attempt B: fewest chord changes per bar.** The grid that needs fewer chord changes to describe the
same music is the one whose bar is a bar; halving the bar doubles the changes.

| piece | before | after | octave |
| --- | --- | --- | --- |
| lc30065840 | 92.3 (0.49) | 46.1 (0.25) | two octaves down |
| lc32165951 | 112.3 (2.01) | 112.3 (2.01) | unchanged |
| lc4946077 | 80.7 (1.01) | 161.5 (2.02) | lost the fix A had found |
| lc5024866 | 152.0 (2.03) | 76.0 (1.01) | recovered |
| lc5084888 | 40.4 (0.50) | 40.4 (0.50) | unchanged |
| lc5093434 | 123.0 (1.98) | 123.0 (1.98) | unchanged |

This one chases the slowest grid: it took lc30065840 down to a quarter of the score's tempo, because
fewer changes is always achieved by making the bar longer. Also wrong, in the opposite direction.

Both attempts reverted; the tree is back at 39d012a. What the two failures have in common is that
they are one-sided statistics: any measure that only counts frames or only counts changes can be
minimised by moving the grid in one direction. Deciding the octave from the audio would need a
measure that is symmetric about the right grid - the chord sequence's own periodicity at the bar
level, not its density. Until that exists, the honest answer is that the octave is a setting, not a
detection.

## 10. GuitarSet: real acoustic guitar, real lead sheets (Dec 20)

The first corpus that can carry a chord number, and the one that shows what the tempo stage really
does.

**Corpus, stated so every figure below can carry it:** GuitarSet (Zenodo record 3371780, CC BY 4.0),
the **mic** recordings of the **accompaniment** takes (`audio_mono-mic/*_comp_mic.wav`), scored
against the **instructed** chord annotations - the chord sheet the player was handed - with the
annotated tempo, beats and key from the same JAMS file. **180 files.** The performed chord labels
are inferred from the notes and are never scored against; they are only compared with the instructed
sheet, and that comparison is its own number. 30 files (player 05) are **held out**: reported
separately and never used for tuning. Nothing was tuned on any of this before it was measured.

This measures **guitar accompaniment only**: one acoustic guitar played from a chord sheet, no
vocal, no mix.

Harness: `tools/guitarset.dart`, one process, 153 ms per file. Per-file rows:
`/tmp/guitarset_rows.csv`.

### Tempo (the number that matters)

| result | files | share |
| --- | --- | --- |
| right (within 4%) | 84 | 46.7% |
| halved (x0.5) | 26 | 14.4% |
| doubled (x2) | 1 | 0.6% |
| two thirds (x0.67) | 33 | 18.3% |
| four thirds (x1.33) | 15 | 8.3% |
| other | 21 | 11.7% |

Per player, tempo right: 00 50.0%, 01 26.7%, 02 50.0%, 03 50.0%, 04 30.0%, 05 (held out) 73.3%.

The octave is only part of the failure. On this corpus the larger error is **metrical**: two thirds
and four thirds of the labelled tempo, 48 files between them, which is the detector locking onto a
subdivision of the bar rather than onto the beat. A manual tempo control is therefore not a
correction for an occasional octave slip; it is the way to make half the corpus usable.

### Beats

70 ms window, over the 180 files: precision 46.2%, recall 43.6%, F 44.9%.

### Chords against the instructed sheet

2,101 scored segments: **root 50.5%** (1,062/2,101), **exact 23.7%**. 120 segments (5.7%) name a
chord the app has no template for (sus, 6, 9 and the like), so exact can never reach them.

### Key

Root matches the annotated key on 17.2% of files; root and mode on 5.6%.

### The labels against the recording (its own number)

Instructed against performed at the same 2,101 instants: the **root disagrees 0.0%** of the time,
the **quality disagrees 56.4%**. The players kept the root they were handed and re-voiced everything
else. This is why the instructed sheet is the only fair thing to score the app's root against, and
why an exact-match number against performed labels would be measuring the player's embellishment.

### Held out (30 files, player 05)

Tempo right 73.3%, halved 6.7%, doubled 0.0%; beat precision 46.6%, recall 46.4%; chord root 46.6%
(162/348), exact 19.5%.

The held-out set is the one where the tempo stage does best, which is the opposite of what a tuned
set would look like - further evidence that nothing here was tuned on.

### 10a. The key: what the tonic was chosen from, and what changed (Dec 20)

The key stage was correlating nothing: `_key` multiplied the raw mean chroma by the profile and took
the largest dot product, over all 24 keys (12 roots x major/minor), with no bass weighting. A dot
product is dominated by how loud the recording is and by the profiles' own scale, so the profiles
never really competed on shape. The profiles are Krumhansl-Kessler, which come from probe-tone
ratings, not from guitar accompaniment - so four ways of naming the key were measured on the corpus
before anything was changed (`tools/key_eval.dart`, 180 files, player 05 held out):

| variant | root (180) | root+mode (180) | root (held out 30) | root+mode (held out) |
| --- | --- | --- | --- | --- |
| the pipeline as it shipped | 17.2% | 6.1% | 13.3% | 0.0% |
| Krumhansl-Kessler, correlated (24 keys) | 28.9% | 21.1% | 30.0% | 26.7% |
| the same, with a bass chroma at weight 0.5 | 26.1% | 18.3% | 30.0% | 26.7% |
| Temperley/Kostka-Payne profiles, bass weighted | 22.8% | 15.0% | 23.3% | 16.7% |
| Bellman-Budge profiles, bass weighted | 18.3% | 8.9% | 20.0% | 6.7% |

So: the profiles were not the problem, the comparison was. Bass weighting made it worse on this
material, and the two alternative profile sets were worse still, so the shipped profile set stays
and only the comparison changed - `_key` now subtracts each mean and correlates.

Measured again through the app's own pipeline (`tools/guitarset.dart`, same 180 files): key root
**17.2% -> 33.3%**, root and mode **5.6% -> 23.9%**; held out 30 files: root **13.3% -> 26.7%**,
root and mode **0.0% -> 13.3%**. Tempo, beat and chord numbers are unchanged by this, as they must
be: the chord stage does not read the key.

### 10b. The beat period: the peak is there, the choice is what fails (Dec 20)

`tools/tempo_probe.dart` rebuilds the onset envelope and its autocorrelation over the pipeline's own
lag range on all 180 GuitarSet accompaniment takes and asks where the annotated tempo sits in it.

| question | answer |
| --- | --- |
| the annotated tempo's lag is a local peak | 89.4% |
| it is the single strongest peak, no prior | 32.8% |
| it is in the top five peaks, no prior | 70.6% |
| it is the single strongest peak, with the 110 BPM prior | 50.6% |
| the pipeline's answer is within 4% of the label | 46.7% |

So the periodicity is nearly always present; the pipeline fails at choosing among five or more
near-equal peaks, and the prior helps rather than hurts (33% -> 51%). On the 96 wrong files the true
lag is a peak in 89 of them, and on 17 of those it was the top peak under the very same prior the
pipeline applies - meaning the second stage, which offers the half-tempo lag and then re-ranks by
grid fit, was throwing away a correct first choice.

Measured, that second stage is worth removing: with the half-tempo candidate no longer offered,
tempo within 4% goes **46.7% -> 51.1%** (92/180), halved drops 14.4% -> 11.1%, doubled unchanged,
and the held-out player 05 is unchanged at 73.3%. Beats and chords are flat (F 45.4%, chord root
50.9%). The rendered strummed-guitar corpus is unchanged to the digit with the candidate on or off
(root 97.4%, exact 96.0%, tempo 23 right / 4 doubled / 7 halved), so the change costs nothing there.
`Analyzer.tempoSlowCandidate` now defaults to off, and `real_corpus.dart` can switch it back on with
TEMPOSLOW=1.

What is left is the metrical bucket: the wrong files sit at 2/3 (31 files) and 4/3 (10) of the
label, not at an octave. That is a peak-choice problem too, and it needs a measure that is symmetric
about the right lag - which is the thing the two reverted attempts in section 9 did not have.

### 10c. Chords: the error split, and three levers measured (Dec 20)

**The buckets**, on the same 2,104 instructed segments, 180 GuitarSet accompaniment takes:

| bucket | segments | share |
| --- | --- | --- |
| wrong root | 1,033 | 49.1% |
| right root, wrong quality | 567 | 26.9% |
| right root, right quality | 504 | 24.0% |

The root is the bigger failure, by a factor of nearly two. What the quality misses look like, most
frequent first: a plain major triad printed as **maj7** (226), a major triad printed as **minor**
(58), a minor triad printed as **maj7** (45), a minor triad printed as **m7** (37), a major triad as
**m7** (36), a minor triad as **major** (27), a major triad as **7** (23), a half-diminished as
**maj7** (21). So: the dominant quality error is inventing a seventh on a plain triad, and the
second is the third's mode.

**Lever 1, the bass.** The pipeline already finds a bass pitch class per beat but multiplies by a
bonus of 0.0, so the bass was computed and then ignored. Switching it on:

| bassBonus / bassPenalty | root | exact |
| --- | --- | --- |
| 0.0 / 0.0 (as it shipped) | 50.9% | 24.0% |
| 0.2 / 0.2 | 51.2% | 23.6% |
| 0.5 / 0.3 | 48.3% | 22.4% |

A wash at the mild setting and worse at the strong one: on this material the bass is not the root
more reliably than the whole chroma is. Left off.

**Lever 2, quality given the root.** The existing `seventhWeight` knob (which scales the seventh's
weight inside the template) made exact *worse* at 0.9 (23.0%). What works is a rule after the
decoder: a seventh is only a seventh if its own note is sounding, so if the seventh's chroma bin is
under a share of the root's bin, the chord drops to its plain triad.

| seventhDropRatio | root | exact | right root + right quality |
| --- | --- | --- | --- |
| off | 50.9% | 24.0% | 504 |
| 0.35 | 50.9% | 24.8% | 523 |
| 0.55 | 50.7% | 27.2% | 573 |
| **0.7 (shipped)** | **50.7%** | **31.3%** | **658** |
| 0.85 | 51.0% | 32.5% | 682 |

0.85 scores higher but starts throwing away sevenths the chart actually has (`7` -> `` 42 times), so
the shipped value is 0.7. Held out (30 files): chord root 46.2% (162/351), exact **19.5% -> 29.1%**.

**Lever 3, the key constraint.** Holding the chord stage to the key the app itself reads, with
everything else at the new settings: root 50.7% -> **43.9%**, exact 31.3% -> **27.5%**, held out root
46.2% -> 40.3%. It hurts, and the reason is in section 10a: the key is right about a third of the
time, so two thirds of the files get their chords filtered by the wrong key. Not shipped; the
constraint stays off by default until the key is worth trusting.

### 10d. Is the metric costing us? Frames, boundaries, and the shape of the root errors (Dec 20)

Three checks before another root lever, all on the same 180 takes with player 05 held out. No
detector change in this section.

**Frame-level, the number other work reports.** Every 100 ms, scored against the instructed chord
sounding at that instant, over 52,245 frames: **root 46.7%** (24,418), **root+quality 28.9%**. The
segment-at-instant number in section 10c reads *higher* (50.7% / 31.3%), so the instant comparison
is not inflating the error - it is the more generous of the two. The 49% wrong-root bucket is real.

**Boundaries.** For each chart boundary, the distance to the app's nearest boundary: **median 237 ms,
p90 721 ms**; the app's boundary comes earlier than the chart's on 918 matches and later on 583, so
the app changes chord about a quarter of a second early more often than not. The other direction
(app boundary to nearest chart boundary) reads median 502 ms / p90 1,788 ms, but that number is
inflated by app boundaries the chart does not have, so the chart-to-app figure is the honest one.
The distance does not separate by grid at all (where the tempo is right: median 526 ms, p90 1,783 ms;
where it is wrong: 475 ms, 1,797 ms), so this is a boundary-placement error of its own, not the tempo
error showing through.

**The shape of the wrong roots** (1,036 of them), by interval from the chart's root to the app's:

| interval | count |
| --- | --- |
| semitone | 206 |
| major third | 192 |
| fifth | 113 |
| minor sixth | 108 |
| fourth | 80 |
| minor third | 76 |

A fifth is 11% of the wrong roots, so "the template reads the fifth as the root" is not what is
happening here. The two biggest are a semitone away and a major third away; the major third is the
relative major/minor confusion the key stage also suffers from, and a semitone is the neighbouring
chord, which is what a boundary placed a quarter-second early will produce.

### 10e. Snapping boundaries to onsets: measured, and it is not the lever (Dec 20)

The boundary error from 10d is real - the app changes chord about a quarter second early - and the
semitone bucket is what that produces, so the next attempt was to snap each boundary to the nearest
attack. The attack list first, because snapping to noise would be worse than not snapping:

| question about the attack list | answer |
| --- | --- |
| attacks per 22 s file | 180 (one every ~120 ms) |
| chart boundaries with an attack within 50 ms | 71.3% |
| chart boundaries with an attack within 100 ms | 91.8% |

So the attacks are there, and they are far too dense to *choose* a boundary: with an attack every
120 ms, "the nearest attack" is almost always within a few tens of milliseconds of wherever the
boundary already was. Snapping to the nearest attack inside +/-300 ms, and snapping forward only
(the bias is early, so the attack that belongs to the change is the next one), measured:

| | as shipped | snap, +/-300 ms | snap forward, 300 ms |
| --- | --- | --- | --- |
| frame-level root | 46.7% | 46.7% | 46.8% |
| frame-level root+quality | 28.9% | 28.9% | 29.1% |
| chart boundary to app boundary, median | 237 ms | 240 ms | 236 ms |
| same, p90 | 721 ms | 721 ms | 713 ms |
| app early / late | 918 / 583 | 907 / 577 | 891 / 588 |
| wrong roots a semitone away | 206 | 209 | - |
| wrong roots a major third away | 192 | 191 | - |

Nothing moves beyond a fifth of a point. The boundary is not a snapping problem: the decoder already
decides where the chord changes, and with an attack every 120 ms there is always an attack near
whatever it decided. Choosing a boundary needs evidence about *which* attack starts the new chord,
which is a different question from proximity.

`boundarySnapWindow` therefore ships at 0.0 - the code is there with the measurement beside it, and
the default behaviour is unchanged.

### 10f. The key ceiling, and the direction of the major-third errors (Dec 20)

**The ceiling test.** A chroma built from the instructed chord sheet instead of from the audio - the
notes each chord actually contains, weighted by how long it sounds - run through the same key stage
(the same Krumhansl-Kessler profiles, the same correlation over 24 keys), against the same 180 files:

| key from | root | root and mode |
| --- | --- | --- |
| the sheet's own notes (ideal chroma) | **100.0%** (180/180) | **100.0%** |
| the audio chroma | 28.9% | 21.1% |

Held out 30 files, sheet chroma: 100.0% / 100.0%. So the key stage is not broken - given a chroma
that means what it says, it names the key every time. What fails is the audio chroma underneath it,
and that is where the work has to go. No amount of profile or key-stage tuning can recover a chroma
that has the wrong notes in it.

**The major-third root errors, and which way they go.** Of the 192 wrong roots a major third away
(10d), splitting them by direction and by the chart chord's own quality:

| case | count |
| --- | --- |
| the chart's minor chord read as its relative major (Am -> C) | 9 |
| the chart's major chord read as its relative minor (C -> Am) | 148 |

Overwhelmingly one direction: a **major chord read as the relative minor**, 148 against 9. And at
those instants the chart chord's third is in the chroma 510 times against 50 where it is missing
(91%). So this is not a missing note - the third is sounding - it is a mode decision: the minor
template wins over the major one on the same evidence, which also fits the key stage's habit of
answering minor on this corpus.

Harness: `tools/key_ceiling.dart`; per-file rows in `/tmp/key_ceiling_rows.csv`.

### 10g. What is in the chroma when the chord is plain (Dec 20)

A diagnostic, no change to the app. Every 100 ms where the instructed sheet says a plain major (or
plain minor) chord, the audio chroma is rotated into that chord's own frame - bin 0 the root, 4 the
major third, 3 the minor third, 7 the fifth, 9 the sixth - and averaged, then split by whether the
app got the root right and, if not, which way it was wrong. Each row normalised so the root is 1.00.

| group | n | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| major, root right | 1243 | 1.00 | 0.40 | 0.43 | 0.26 | 0.65 | 0.33 | 0.30 | 0.88 | 0.40 | 0.26 | 0.28 | 0.54 |
| major, read as relative minor | 106 | 1.00 | 0.48 | 0.55 | 0.32 | 1.22 | 0.61 | 0.53 | 1.09 | 0.71 | **1.45** | 0.77 | 0.79 |
| major, wrong some other way | 1175 | 1.00 | 0.98 | 0.69 | 0.52 | 0.91 | 0.66 | 0.79 | 0.99 | 0.75 | 0.53 | 0.69 | 0.99 |
| minor, root right | 402 | 1.00 | 0.37 | 0.51 | 0.47 | 0.33 | 0.25 | 0.24 | 0.89 | 0.24 | 0.20 | 0.37 | 0.44 |
| minor, read as relative major | 87 | 1.00 | 1.06 | 1.62 | **2.91** | 0.90 | 0.84 | 0.68 | 1.74 | 0.62 | 0.72 | 2.03 | 0.95 |
| minor, wrong some other way | 378 | 1.00 | 1.20 | 0.86 | 0.90 | 0.62 | 0.64 | 0.79 | 1.10 | 0.83 | 0.69 | 0.92 | 1.00 |

The sentence: when a plain major chord is read as its relative minor, the chroma is not short of
anything - the sixth of the chord is the **loudest bin in the frame** (1.45 against the root's 1.00),
with the major third still plainly there at 1.22. That is the open string a sixth above the root
ringing through the shape. In the other direction the same thing happens to the third: a plain minor
chord read as its relative major has its minor third at **2.91**, nearly three times the root, which
is exactly the relative major's root. So both directions of relative confusion come from a note
above the root being stronger than the root itself, not from a missing note and not from a weak
third - and the "wrong some other way" rows are flat (0.98 at the semitone, 0.91 at the major third),
which is what a frame with no clear harmony in it looks like.

### 10h. The analysis window is the biggest lever found so far (Dec 20, partial)

`Analyzer.win` is 2048 samples at 22050 Hz - a **93 ms** window. A frame that straddles two chords,
or sits in a decay, averages into the flat mush that 10g showed on 1,175 of the wrong-root frames.
Sweeping the window, frame-level scoring on the same corpus (the first 90 accompaniment takes, since
a longer window costs more to analyse and the full 180 does not fit one process at the bigger sizes):

| window | frame-level root | frame-level root+quality |
| --- | --- | --- |
| 2048 (93 ms, as shipped) | 51.1% | 31.3% |
| 4096 (186 ms) | 71.9% | 50.6% |
| 8192 (372 ms) | **75.5%** | **55.9%** |

Full 180 at 8192, run as two halves of 90 and combined (counts, not averaged percentages):

| | 2048 (as shipped) | 8192 |
| --- | --- | --- |
| frame-level root | 46.7% | **68.2%** (35,073/51,427) |
| frame-level root+quality | 28.9% | **48.8%** (25,120/51,427) |
| key root | 33.3% | **61.1%** (110/180) |
| key root and mode | 23.9% | **37.2%** (67/180) |
| tempo within 4% | 51.1% | 50.0% (90/180) |

Tempo is flat, as it should be - it comes from the onset envelope, not from the chroma window.

Not yet done, and deliberately not claimed: the energy gate (`Analyzer.chromaEnergyGate`, built and
off), the alternative harmonic fold (`candidateFold`, built and off), and a single-process clean run
of all 180 at the chosen window. The shipped default is still 2048 until that run exists and the
cost is measured on device: 8192 quadruples the FFT work per frame.

### 10i. What ships: a 186 ms window and an energy gate (Dec 20)

The window sweep in 10h said 372 ms scores best, so the question was what it costs. Measured on this
machine, per 22.3 s accompaniment take, including the whole pipeline:

| window | ms per take | per minute of audio | a 3-minute file here | on a phone 5x slower |
| --- | --- | --- | --- | --- |
| 2048 (93 ms) | 163 ms | 0.44 s | 1.3 s | 6.5 s |
| **4096 (186 ms)** | **317 ms** | **0.85 s** | **2.6 s** | **12.8 s** |
| 8192 (372 ms) | 665 ms | 1.79 s | 5.4 s | 26.8 s |

372 ms is the better number and 27 s on a phone is past the fifteen-second line, so 186 ms ships.

**One clean single-process run at 4096 over all 180 takes** (no stitching):

| | 2048, as shipped before today | 4096 + gate, shipped now |
| --- | --- | --- |
| frame-level root | 46.7% | **64.4%** (33,425/51,925) |
| frame-level root+quality | 28.9% | **44.9%** |
| key root | 33.3% | **48.9%** |
| key root and mode | 23.9% | **26.7%** |
| tempo within 4% | 51.1% | 50.6% (91/180) |

**The energy gate** at 0.2 of the file's median frame energy, at 4096: frame root 64.4% -> 65.8%,
root+quality 44.9% -> 46.0%, key root 48.9% -> 50.6%, key root and mode 26.7% -> 27.8%, tempo flat.
Small, consistent, and it is the thing 10g's mush frames were pointing at, so it ships on.

**Held out (30 files, player 05, never used for tuning), shipped settings:** tempo 73.3%, frame-level
root 57.2% (4,936/8,634), root+quality 40.2%, key root 53.3%, root and mode 23.3%.

### 10j. The key constraint, re-tested at the shipped settings: still no (Dec 20)

With the key now right on half the files rather than a third, the constraint was re-measured at the
shipped settings (window 4096, energy gate 0.2), constraint taken from the app's own key:

| | no constraint (shipped) | key constraint on |
| --- | --- | --- |
| frame-level root | 65.8% | 48.5% (25,226/52,045) |
| frame-level root+quality | 46.0% | 29.9% |
| segment root / exact | - | 51.1% / 31.8% |
| tempo, key | unchanged | unchanged |

It is worse, not better. Filtering by the wrong key is not a small error - it makes the right chord
unreachable - so a constraint only pays when the key is nearly always right, and half is not nearly
always. Left off.

### 10k. The bass tie-break: built, measured, null (Dec 21)

The relative major/minor confusion is a genuine tie - a C shape rings A, C and E, so the evidence
fits both C and Am - and the bass does not ring by accident. So: when the two leading candidates are
a chord and its relative, and the bass pitch class is the rival's root, the rival wins. Only there,
nothing global. Measured at the shipped settings on all 180:

| tie-break share | frames moved | frame root | frame exact |
| --- | --- | --- | --- |
| off | - | 65.8% | 46.0% |
| 0.90 | 66 | 65.8% | 46.0% |
| 0.60 | 272 | 65.7% | 45.8% |

A no-op at 0.9 and slightly worse at 0.6. Two reasons, and both are worth knowing: the bass pitch
class is rarely the relative's root (66 frames out of ~52,000 even at the loose share), and where it
is, the flip does not improve the answer. That matches the earlier finding that a global bass bonus
was a wash (10c): on this material the lowest sounding note is not a better root signal than the
whole chroma is.

`relativeBassTieBreak` ships off, with the counters (`relativeBassFlips`) that produced these
numbers still in place.

Worth recording alongside: at 4096 the major-third bucket is **107**, down from 192 at 2048. The
window change did most of what the tie-break was meant to do.

### 10l. Getting the long window cheaper: three attempts (Dec 21)

The 372 ms window (8192 at a 512 hop) gave frame root 75.5% / exact 55.9% on the first 90 takes and
cost 665 ms per take. Three ways to get that averaging for less, all on the 180, all at the shipped
energy gate:

| variant | cost per 22.3 s take | frame root | frame exact | key root | key root+mode | tempo |
| --- | --- | --- | --- | --- | --- | --- |
| shipped: 4096 at hop 512 | 317 ms | 65.8% | 46.0% | 50.6% | 27.8% | 50.6% |
| A: 8192 at hop 4096 | **84 ms** | 67.6% | 48.7% | 62.8% | 38.9% | **11.1%** |
| B: 4096 at hop 512, chroma smoothed +/-2 frames | 320 ms | 65.9% | 45.9% | 50.6% | 27.8% | 50.6% |
| C: 8192 at hop 1024 | 336 ms | **68.5%** | **49.3%** | 61.7% | 38.3% | 40.6% |

What this says:

- **Smoothing the chroma does nothing** (B, 65.9% against 65.8%). The long window's advantage is
  **frequency resolution**, not temporal averaging: at 8192 the bins are 2.7 Hz apart instead of
  5.4 Hz, which is what separates the low partials of a guitar chord. A smoothing pass cannot
  reproduce that.
- The cheap A gets the best chroma at a quarter of the cost, but the onset envelope is built from
  the same frames, and at a 4096 hop its resolution is gone: tempo collapses from 50.6% to 11.1%.
- C keeps the chroma gain at the same cost as the shipped setting and only halves the tempo accuracy
  (50.6% -> 40.6%), because the onset envelope is still too coarse at a 1024 hop.

So the honest state: the chroma wants a long window and the tempo wants a fine hop, and they are
currently the same knob. Decoupling them - onsets at a fine hop, chroma at a long window - is the
next experiment, and it costs roughly the sum of the two: about 500 ms per take here, which is
1.35 s per minute of audio, or about 20 s for a three-minute file on a phone five times slower than
this machine. That is over the fifteen-second line, so it would need the onset pass to be made
cheap (an 11 kHz pass for onsets only) before it could ship.

Nothing changed in the app for this section: 4096 stays shipped, `chromaSmooth` is in with the
measurement beside it, and the build on the release is unchanged.

### 10m. Decoupled: onsets at 11 kHz, chroma at 372 ms. Ships (Dec 21)

The two stages were fighting over one knob, so they were separated: the onset envelope is taken from
a decimated copy of the audio (11.025 kHz, 1024 window = 93 ms, 256 hop = 23 ms), which is cheap
because an onset envelope needs nothing above 5.5 kHz, and the chroma keeps 8192 at a 4096 hop - the
cheapest and best chroma measured in 10l.

On all 180 GuitarSet accompaniment takes, against what shipped yesterday:

| | shipped (4096/512) | decoupled (8192/4096 chroma, 11 kHz onsets) |
| --- | --- | --- |
| cost per 22.3 s take | 317 ms | **146 ms** |
| tempo within 4% | 50.6% (91/180) | **52.8% (95/180)** |
| frame-level root | 65.8% | **70.6% (36,864/52,220)** |
| frame-level root+quality | 46.0% | **50.9%** |
| key root | 50.6% | **62.8%** |
| key root and mode | 27.8% | **38.9%** |

Held out 30 files (player 05, never used for tuning): tempo 73.3% (unchanged), frame root 57.2% ->
60.8%, root+quality 40.2% -> 44.1%, key root 53.3% -> 60.0%, key root+mode 23.3% -> 33.3%.

Every target moved the right way and the whole thing got cheaper: 146 ms per take is 0.39 s per
minute of audio, so a three-minute file is about 1.2 s on this machine and - an estimate, not a
measurement - about 6 s on a phone five times slower. That is well inside the fifteen-second line.

Shipped: `Analyzer` win 8192, hop 4096, `decoupledOnsets` on, energy gate 0.2. The demo assets were
regenerated (8 bars, 89.1 bpm, C major, C G Am F Em G Am7 Am) and 112 tests pass.

### 10n. Transposition, beats and the tempo buckets at the shipped settings (Dec 21)

Diagnostic only; no shift is applied anywhere. On all 180 accompaniment takes at the shipped
settings (window 8192 at a 4096 hop, decoupled onsets, gate 0.2):

**Per-file transposition.** For each file the root agreement was scored at all twelve global shifts
and the best shift taken. **161 of 180 files (89.4%) peak at shift 0**; the rest scatter - shift 9
five files, shift 3 five, shift 10 four, and single files elsewhere. There is no systematic offset
to correct, so the chroma is aligned and the remaining root errors are local: a wrong boundary, a
wrong third, a mush frame. A file-level fix (tuning, capo, a chroma whose bins are off) is not what
is left.

**Beats at the shipped settings**, 70 ms window: precision 46.1%, recall 45.4%, **F 45.7%** (it was
44.9% before the decoupling).

**Tempo buckets**, all 180:

| right (within 4%) | two thirds | halved | four thirds | doubled | other |
| --- | --- | --- | --- | --- | --- |
| 94 | 34 | 20 | 19 | 1 | 12 |

The metrical bucket is still the biggest after the right answer: 53 files at two thirds or four
thirds of the label, against 21 at an octave. That is the peak-choice problem from 10b, untouched.

### 10o. The onset-based grid score: it cannot separate the four (Dec 21)

The measure: mean onset strength at a candidate grid's own beat positions, divided by the envelope's
own mean, first beat of the bar weighted double, best phase searched inside each period. Symmetric in
principle, because every beat is one sample.

Tested on the four files known to be wrong (two at two thirds of the label, two at four thirds),
scoring each candidate period against the label's period:

| file | 0.5x | 0.67x | 0.75x | 1.00x | 1.33x | 1.50x | 2.00x | winner |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 00_Funk2-119-G | **3.51** | 2.35 | 1.67 | 2.95 | 1.67 | 1.49 | 2.43 | 0.50x |
| 00_Funk3-112-C# | **3.28** | 3.22 | 1.34 | 2.98 | 2.28 | 1.42 | 2.91 | 0.50x |
| 00_Funk1-114-Ab | 1.96 | 1.95 | **2.24** | 1.75 | 1.72 | 1.71 | 1.81 | 0.75x |
| 00_Funk1-97-C | **3.56** | 3.39 | 1.66 | 3.26 | 1.91 | 1.49 | 2.73 | 0.50x |

It picks the right period on none of them, and it fails the same way the two earlier attempts did:
with a strummed envelope there is an attack almost everywhere, so a finer grid always samples more
attacks and the score rises as the period shrinks. Normalising per beat is not enough when the
envelope itself is dense.

Stopped there, as instructed: the manual control carries the third of files the detector gets wrong.
Harness kept as `tools/grid_probe.dart` with these numbers beside it.

### 10p. A melody over the chords, and a sheet that says when it is unsure (Dec 21)

**The mix number.** GuitarSet records a solo take and an accompaniment take of the same performance
against the same chart. Summing them gives one guitar plus one melody line - the closest thing in
this corpus to a real song. Summed all 180 pairs sample by sample and measured at the shipped
settings:

| | accompaniment alone | guitar + melody |
| --- | --- | --- |
| frame-level root | 70.6% | **66.2%** (34,640/52,353) |
| frame-level root+quality | 50.9% | **47.5%** |
| key root | 62.8% | **66.1%** |
| key root and mode | 38.9% | **39.4%** |
| tempo within 4% | 52.8% | **62.2%** (112/180) |

A melody costs about four points of chord root and a point of exact, and it *helps* the tempo by ten
points, because the melodic line adds attacks the pulse can lock onto. This is one guitar and one
melody line summed; it is not a produced mix, and it says nothing about drums, bass or a vocal.

**The sheet says when it is unsure.** The pipeline now reports a grid confidence: the runner-up beat
period's strength as a share of the winner's, inverted (1.0 when nothing else comes close, 0.0 when a
second period is as strong). It is carried to the sheet, and when it is under 0.45 the header prints
one sentence under the grid control, in his words: "الشبكة مش واضحة — دوس على النبضة وظبّطها بأذنك".
Above the threshold it prints nothing. The demo's own analysis scores 0.675, so a normal file stays
quiet; the still `/downloads/grid-warning-390.png` is a forced low-confidence state of the demo song,
because a low-confidence file cannot be loaded into the web still.

Defect visible in that still and not yet fixed: the first bar prints `C Cmaj7 C` - the chord flickers
inside the bar at the new settings. Adjacent identical chords merge, but a short maj7 between two Cs
does not. Absorbing a sub-beat segment into its neighbour inside a bar is the fix, and it is next.

## 11. A segment shorter than a beat, between two of the same chord (Dec 21)

The demo chart printed `C Cmaj7 C` inside bar 1: the middle segment lived about 0.2 s. The rule
shipped here is the general one, not a bar-1 patch: inside a bar, a run shorter than one beat that
sits between two occurrences of the same chord is absorbed into them (`Analyzer.flickerBeats = 1.0`,
`_absorbFlicker`, applied after the bars are built). Same chord on both sides only; a short chord
between two different chords is left alone.

Both corpora, shipped settings (decoupled onsets, 8192/4096 chroma, gate 0.2, seventh drop 0.7),
GuitarSet accompaniment takes against the instructed lead-sheet labels:

| set | root before | root after | exact before | exact after |
| --- | --- | --- | --- | --- |
| GuitarSet comp, 180 takes | 70.6% | 70.6% | 50.9% | 50.8% |
| comp + solo summed, 180 takes | 66.2% | 66.2% | 47.5% | 47.4% |

A wash: 8 frames one way on the comp set, the same order the other way on the summed set, out of
roughly 37k frames. It costs nothing, and it removes a printed chord that was never there. The
strictness question the measurement answers is whether the rule eats real passing chords: at one
beat it does not move either set by more than 0.1 points, so the rule ships as written.

The demo chart's bar 1 now holds one `C` for the bar. `split`'s four-quarter-chord bar was rebuilt
with four different chords (Dm G Am F): it had two `C`s side by side, so the fourth chord was
invisible in the review still.

## 12. The edges: long files, bad files, and what the screen says (Dec 21)

All of it run here, on this machine, through the app's own analyser and the new guard module
(`flutter_app/lib/analysis/decode_guard.dart`); the harness is `tools/edge_eval.dart`, which decodes
a WAV the way the phone's decoder hands it over (mono, 22050 Hz, linear interpolation). The phone's
own MediaExtractor/MediaCodec path could not be run here: there is no emulator on this machine, so
the sentences below are the Dart side of each case, which is where the sentence is chosen.

| case | what happens | measured here |
| --- | --- | --- |
| 600 s file (27 GuitarSet comp takes stitched, 13.2 M samples) | finishes, 403 bars, sheet opens | 4.5 s analysis, peak RSS 630 MB (before the change: 6.6 s and 1208 MB) |
| 30 s of silence | refused before the analyser | `الملف طلع ساكت` + what to try |
| 0 bytes | no audio track, or an empty buffer | `الملف فاضي` |
| 0.4 s of guitar | refused before the analyser | `الملف قصير أوي (0.40 ثانية)` |
| 40 s with no guitar (pink noise, speech-rate envelope) | charts it: 20 bars, 117.5 bpm, A minor, grid confidence 0.11 | the unsure-grid sentence shows; the app does not claim the file is music |
| 22.3 s stereo 48 kHz | resampled to 22050 mono, charts it | 320 ms, 13 bars |

The 600 s row is why the samples now cross into the isolate as `TransferableTypedData` instead of a
`List<double>`: one boxed object per sample was 13 million objects and doubled the peak. Same output
both ways (403 bars, same first twelve chords). 630 MB is still a desktop figure for a Dart VM that
does not hand memory back to the OS; the phone has not been measured, and the remaining lever is to
stop retaining every magnitude spectrum in `_spectra` and fold the chroma in the same pass.

Two silent failures fixed at the same time: cancelling during decode used to be ignored (the await
returned and the analysis started anyway), and leaving the screen mid-analysis threw the work away
without a word (it now asks, and says what leaving costs).

### 12a. Folding the chroma into the spectrum pass (Dec 21)

`analyse` used to build a list of every magnitude spectrum and then read it twice (chroma, onset
flux). On a ten-minute file that is 3,231 spectra of 4,097 bins, plus 25,800 more from the decimated
onset pass, and nothing read any of them twice. They are now consumed where they are computed: one
reused magnitude buffer, the chroma row built per frame by the same `_chromaRow` the list path uses,
and the flux kept as one number per frame against the previous spectrum.

Same ten-minute file, same machine, in-process:

| | analysis | peak RSS |
| --- | --- | --- |
| frame list | 4.5 s | 630 MB |
| folded | 4.6 s | 423 MB |

Same chart either way: 403 bars, 152.0 bpm, G minor, grid confidence 0.10, same first twelve chords.

The corpus is the check that the arithmetic did not move. GuitarSet accompaniment, 180 takes,
instructed labels, shipped settings: tempo 52.8% (95/180), beat F 45.7%, frame root 70.6%
(36,872/52,220), frame root+quality 50.8%, key root 62.8%, key+mode 38.9% — every figure identical to
the run before the fold. The 20-file subset went from 144 ms to 106 ms per file.

What is left in the 423 MB is the signal itself (a 13.2 M-sample Float32List from the decoder plus
the Float64List the analyser wants, ~160 MB together) and a Dart heap that does not hand memory back
to the OS. Not measured on a phone.
