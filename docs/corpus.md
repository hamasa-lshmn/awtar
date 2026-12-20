# The real-recording chord corpus: what it is, and what it still needs

The Phase 1 promise is a chord-accuracy number measured on real recordings that come with a
published chart. This file records the corpus, the protocol, and what has been checked so far, so
the next person does not repeat the search.

## Protocol (agreed)

- The chart gives one chord per bar. The app gives one chord per bar from its own downbeat grid.
- Bar k of the app is compared to bar k of the chart.
- A shift of 0-3 bars is searched, because a chart may start on a pickup; the shift used is reported
  with the number.
- Root match is pitch class. Exact match adds the chord quality.
- A song is accepted only if the app's own detected key matches the chart's key. A song whose key is
  misdetected is reported as rejected, not scored.
- One number per song, named by file. No combined figure across songs.
- Public-domain material only, from archive.org.

## Where a chart can come from

archive.org's public-domain audio items carry audio only. Searched: PD-marked audio, guitar items
tagged "chords", items whose description mentions a chord chart, items titled "chord chart". None
bundles a chart with the audio. So a song's two halves come from two published items: a recording,
and a published score or songbook of the same song.

## First pairing verified (Dec 20)

- Recording: `Ukulele Lady`, Arthur Hall and John Ryan, 1924-25 78 rpm, Great 78 Project.
  Identifier `78_ukulele-lady_arthur-hall-and-john-ryan-gus-kahn-richard-a-whiting_gbia0088738b`,
  file `Ukulele Lady - Arthur Hall and John Ryan.mp3` (5.8 MB). Item licence: PD mark.
  Local: `/tmp/corpus2/ukulele-lady-1925.mp3`, decoded to `/tmp/corpus2/ukulele-lady.wav`
  (253 s, 22050 Hz mono) for the analyser.
- Chart: `Ukulele Lady`, 1925 sheet music, Irving Berlin Inc., ukulele arrangement by May Singhi
  Breen. Identifier `ukulele-lady`, file `Ukulele_Lady.pdf` (48 MB scan), OCR text
  `Ukulele_Lady_djvu.txt`, small copy `Ukulele_Lady_text.pdf`. Item licence: PD mark.

### The obstacle this pairing exposes

The 1925 sheet prints **ukulele chord diagrams** above the voice staff, not letter chord symbols,
and its OCR text is unusable for them (the scan is a photographed page; the text layer keeps the
lyrics and loses the grids). Reading the chart therefore means reading six pages of diagrams and
naming each shape in GCEA tuning. That is doable but it is a transcription, and a transcription is
weaker evidence than a chart that prints letters.

So the next search is narrower: a public-domain songbook or sheet that prints letter chord symbols
above the staff (most 1920s "with ukulele accompaniment" sheets print both diagrams and letters on
at least one page; this one does not), for a song that also has a PD recording. Three such songs,
then measure.

## What the measuring harness still needs

`tools/real_corpus.dart` reads a directory of synthetic renders: one `.wav` plus one `.json` per
piece, where the JSON carries the truth as bar start/end in *quarters* and a tempo, so the harness
converts the truth to seconds with the tempo it is given. A real recording has no such truth file;
its bars come from the app's own grid. The measurement needs a sibling harness that takes a `.wav`
and a chart of N chords (one per bar, in order, plus the chart's key), runs `Analyzer().analyse`,
lines the app's bars up with the chart, searches the 0-3 bar shift and prints root / exact /
boundary and the detected key beside the chart's key. Not written yet.
