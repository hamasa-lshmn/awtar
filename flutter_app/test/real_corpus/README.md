# The rendered corpus: real music with labels taken from the score

The chord stage had only ever been measured on signals it was tuned on. This is material it was not
tuned on: real pieces, public domain, rendered to audio by `tools/render_corpus.py`, with one chord
per bar labelled from the notes in that bar.

**Source:** [OpenScore Lieder](https://github.com/OpenScore/Lieder), `scores/…`, 24 pieces across
17 keys (major and minor) and four rendered timbres. The encodings are **CC0 1.0**; the music itself
is public domain. `manifest.json` in the rendered output records the source path and the licence for
every piece.

**How the labels are made.** For each bar the score's own notes are summed by pitch class, weighted by
how long each note sounds, and the best-matching chord is chosen from the app's vocabulary (major,
minor, dim, aug, dominant seventh, major seventh, minor seventh), with a preference for the bass note
as the root. A bar is only labelled when one chord explains at least 55% of its notes — a bar of
chromatic passing motion has no chord to be right or wrong about, and counting it would be measuring
noise. The label is a machine reading of exact pitches, not a human chart; it is independent of the
app's pipeline (which estimates pitch classes from a spectrum) but shares the chord vocabulary.

**How the audio is made.** Additive synthesis from the parsed notes, mono 22050 Hz, with four
timbres (piano, guitar, strings, organ), at the tempo the score marks. It is not a human performance:
it has no timing noise, no vibrato and no room. That makes it an easier test than a recording in some
ways and a harder one in others — every note is exactly where the score says, and there are no
recording artefacts to hide behind.

**Render it:**

    python3 tools/render_corpus.py flutter_app/test/real_corpus/scores /tmp/rendered

**Measure it:**

    dart run tools/real_corpus.dart /tmp/rendered

The Flutter test `test/real_corpus_test.dart` reads `/tmp/rendered` (or `$REAL_CORPUS`) and skips
when the audio has not been rendered.
