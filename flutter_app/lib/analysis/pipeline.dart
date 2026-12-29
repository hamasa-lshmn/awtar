// Pure-Dart audio analysis pipeline orchestrator.
//
// DSP stages live under lib/analysis/stages/:
//   models.dart, fft.dart, wav_decoder.dart, rhythm_stage.dart,
//   tempo_stage.dart, chroma_stage.dart, bar_stage.dart,
//   chord_stage.dart, key_section_stage.dart.

import 'dart:math' as math;
import 'dart:typed_data';

import 'stages/fft.dart';
import 'stages/models.dart';

export 'stages/fft.dart';
export 'stages/models.dart';
export 'stages/wav_decoder.dart';

part 'stages/bar_stage.dart';
part 'stages/chord_stage.dart';
part 'stages/chroma_stage.dart';
part 'stages/key_section_stage.dart';
part 'stages/rhythm_stage.dart';
part 'stages/tempo_stage.dart';

class Analyzer {
  Analyzer({this.sampleRate = 22050, this.hop = 4096, this.win = 8192});

  final int sampleRate;
  final int hop;
  final int win;

  static const _chordTemplates = <String, List<int>>{
    'C': [0, 4, 7],
    'C#': [1, 5, 8],
    'D': [2, 6, 9],
    'D#': [3, 7, 10],
    'E': [4, 8, 11],
    'F': [5, 9, 0],
    'F#': [6, 10, 1],
    'G': [7, 11, 2],
    'G#': [8, 0, 3],
    'A': [9, 1, 4],
    'A#': [10, 2, 5],
    'B': [11, 3, 6],
  };

  /// The chroma the chord stage actually sees, one row per analysis frame. Used by
  /// tools/diagnose.dart to look at what a wrong chord was decided from.
  List<Float64List> chromaFrames(Float64List pcm) {
    final fft = RealFft(win);
    return _chroma(_spectra(pcm, fft), fft);
  }

  /// The magnitude spectra of the frames. Public so the melody transcriber can read the same
  /// frames the chord stage does instead of computing its own FFT.
  List<Float64List> spectra(Float64List pcm) => _spectra(pcm, RealFft(win));

  /// Streams magnitude spectra one frame at a time using reused buffers, avoiding holding hundreds
  /// of megabytes of spectra in memory for long recordings.
  void forEachSpectrum(
      Float64List pcm, void Function(int frameIndex, Float64List mag) visit) {
    if (pcm.length < win) return;
    final fft = RealFft(win);
    final bins = win ~/ 2;
    final re = Float64List(win);
    final im = Float64List(win);
    final window = Float64List(win);
    for (var i = 0; i < win; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
    }
    final mag = Float64List(bins);
    var frameIndex = 0;
    for (var start = 0; start + win <= pcm.length; start += hop) {
      for (var i = 0; i < win; i++) {
        re[i] = pcm[start + i] * window[i];
        im[i] = 0;
      }
      fft.transform(re, im);
      for (var k = 0; k < bins; k++) {
        mag[k] = math.sqrt(re[k] * re[k] + im[k] * im[k]);
      }
      visit(frameIndex++, mag);
    }
  }

  List<Float64List> _spectra(Float64List pcm, RealFft fft) {
    final frames = <Float64List>[];

    for (var start = 0; start + win <= pcm.length; start += hop) {
      final re = Float64List(win);
      final im = Float64List(win);
      for (var i = 0; i < win; i++) {
        // Hann window
        final w = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
        re[i] = pcm[start + i] * w;
      }
      fft.transform(re, im);
      final mag = Float64List(win ~/ 2);
      for (var k = 0; k < win ~/ 2; k++) {
        mag[k] = math.sqrt(re[k] * re[k] + im[k] * im[k]);
      }
      frames.add(mag);
    }
    return frames;
  }

  /// Chroma rows and the onset flux in one pass over the signal. The magnitude spectrum is
  /// consumed where it is computed, because those two are all the rest of the analyser reads.
  /// Keeping every spectrum for a ten-minute file was ~100 MB of buffers nothing read twice.
  /// Same arithmetic as the frame-list path (same window, same FFT, same row builder, same gate),
  /// and the corpus numbers are the check that it stayed the same.
  ({List<Float64List> chroma, List<double> onsets}) _folded(
      Float64List pcm, RealFft fft) {
    final binHz = sampleRate / win;
    const harmonicWeights = [1.0, 0.5, 0.33, 0.25];
    final bins = win ~/ 2;
    final re = Float64List(win);
    final im = Float64List(win);
    final window = Float64List(win);
    for (var i = 0; i < win; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
    }
    final mag = Float64List(bins);
    final prev = Float64List(bins);
    final rows = <Float64List>[];
    final bassRows = <Float64List>[];
    final energies = <double>[];
    final flux = <double>[];
    for (var start = 0; start + win <= pcm.length; start += hop) {
      for (var i = 0; i < win; i++) {
        re[i] = pcm[start + i] * window[i];
        im[i] = 0;
      }
      fft.transform(re, im);
      var energy = 0.0;
      var sum = 0.0;
      for (var k = 0; k < bins; k++) {
        final m = math.sqrt(re[k] * re[k] + im[k] * im[k]);
        mag[k] = m;
        if (k > 0) energy += m;
        final d = m - prev[k];
        if (d > 0) sum += d;
      }
      energies.add(energy);
      flux.add(rows.isEmpty ? 0.0 : sum);
      rows.add(_chromaRow(mag, binHz, harmonicWeights));
      bassRows.add(_bassChromaRow(mag, binHz));
      prev.setAll(0, mag);
    }
    var energyFloor = 0.0;
    if (chromaEnergyGate > 0 && energies.isNotEmpty) {
      final sorted = [...energies]..sort();
      energyFloor = chromaEnergyGate * sorted[sorted.length ~/ 2];
    }
    final chroma = <Float64List>[];
    final bass = <Float64List>[];
    for (var i = 0; i < rows.length; i++) {
      if (energyFloor > 0 && energies[i] < energyFloor) {
        chroma.add(Float64List(12));
        bass.add(Float64List(12));
      } else {
        chroma.add(rows[i]);
        bass.add(bassRows[i]);
      }
    }
    _bassFrames = bass;
    return (chroma: _smooth(chroma), onsets: _normaliseFlux(flux));
  }

  AnalysisResult analyse(Float64List pcm) {
    final duration = pcm.length / sampleRate;
    final fft = RealFft(win);
    if (pcm.length < win) {
      return AnalysisResult(
          bpm: 0,
          beats: const [],
          bars: const [],
          keyName: 'C major',
          gridConfidence: 0.0,
          sections: const [],
          duration: duration,
          rms: const [],
          hopSeconds: hop / sampleRate,
          monophony: 0);
    }

    final frameRate = sampleRate / hop;
    final folded = _folded(pcm, fft);
    // Not done here: subtracting each strong bin's fifth-partial energy from the bin a major third
    // above it, to stop a minor chord's own root from lighting up the major third. It reads well and
    // measures badly, because in a major chord the third IS that bin: on the 90-file dev half,
    // exact 62.2% -> 55.9% at share 0.2 and 49.0% at 0.4, with plain majors read as minors 129 and
    // 203 times. Separating a played third from a partial needs the spectrum, not the folded chroma.
    final chroma = folded.chroma;
    // the onset envelope: at the same frames as the chroma, or from a cheaper decimated pass
    late final List<double> onsets;
    late final double onsetRate;
    if (decoupledOnsets) {
      final half = Float64List((pcm.length + 1) ~/ 2);
      for (var i = 0; i < half.length; i++) {
        final a = 2 * i;
        final b = a + 1;
        half[i] = b < pcm.length ? 0.5 * (pcm[a] + pcm[b]) : pcm[a];
      }
      final onsetAnalyzer =
          Analyzer(sampleRate: sampleRate ~/ 2, hop: onsetHop, win: onsetWin);
      onsets = onsetAnalyzer.onsetEnvelope(half);
      onsetRate = onsetAnalyzer.sampleRate / onsetAnalyzer.hop;
    } else {
      onsets = folded.onsets;
      onsetRate = frameRate;
    }

    // The tempo the autocorrelation likes, and the half-tempo candidate. Between them the one whose
    // bar lines the chord changes actually land on wins; periodicity alone cannot tell a slow bar
    // from two fast ones, and choosing on periodicity alone halved seven of the guitar pieces.
    final candidates = _tempoCandidates(onsets, onsetRate);
    var bpm = candidates.first;
    var beats = _trackBeats(onsets, onsetRate, bpm);
    var chords = _chords(chroma, _bassFrames, beats, frameRate);
    var fit = _gridFit(chords, beats);
    for (final candidate in candidates.skip(1)) {
      final cBeats = _trackBeats(onsets, onsetRate, candidate);
      final cChords = _chords(chroma, _bassFrames, cBeats, frameRate);
      final cFit = _gridFit(cChords, cBeats);
      if (cFit > fit + 0.05) {
        bpm = candidate;
        beats = cBeats;
        chords = cChords;
        fit = cFit;
      }
    }
    final key = _key(chroma);
    final sections = _sections(chroma, frameRate, beats, frameRate);

    var bars = _bars(chords, beats, _bassPerBeat);
    if (flickerBeats > 0) bars = _absorbFlicker(bars, 60.0 / bpm);
    if (boundarySnapWindow > 0) {
      bars = _snapBoundaries(
          bars, _onsetTimes(onsets, onsetRate), boundarySnapWindow);
    }
    // loudness per hop, normalised: the same signal the visuals follow
    final rms = <double>[];
    var peak = 1e-9;
    for (var start = 0; start + win <= pcm.length; start += hop) {
      var sum = 0.0;
      for (var i = 0; i < win; i++) {
        sum += pcm[start + i] * pcm[start + i];
      }
      final v = math.sqrt(sum / win);
      rms.add(v);
      if (v > peak) peak = v;
    }
    for (var i = 0; i < rms.length; i++) {
      rms[i] = rms[i] / peak;
    }

    return AnalysisResult(
      bpm: bpm,
      gridConfidence: (1.0 - _tempoPeakRatio).clamp(0.0, 1.0),
      beats: beats,
      bars: bars,
      keyName: key,
      sections: sections,
      duration: duration,
      rms: rms,
      hopSeconds: hop / sampleRate,
      monophony: _monophony(chroma),
    );
  }

  /// One line or a strummed chord: the share of frames with most of their chroma in one pitch class.
  static double _monophony(List<Float64List> chroma) {
    if (chroma.isEmpty) return 0;
    var dominated = 0;
    for (final f in chroma) {
      var total = 0.0;
      var top = 0.0;
      for (final v in f) {
        total += v;
        if (v > top) top = v;
      }
      if (total > 1e-9 && top / total > 0.42) dominated++;
    }
    return dominated / chroma.length;
  }


  /// because its own harmonics are missing.
  /// each pitch class. A note that is only there as an overtone scores below the note that owns it,
  /// guitar's register, sum the magnitudes at its own harmonics, and take the strongest octave for
  /// So the pitch classes are built the other way round: for every candidate fundamental in the
  ///
  /// chord read as Am7 on the demo recording: the seventh and the sixth were overtones, not notes.
  /// Crediting every bin as if it were a fundamental is what made a C chord read as Cmaj7 and an F
  /// frequency that is also some other note's fundamental — E's third harmonic sits exactly on B.
  /// A note played on a guitar arrives with its overtones, and an overtone is a real bin at a
  ///
  /// How the spectrum becomes twelve pitch classes.

  // ---------------------------------------------------------------- chroma
  static double harmonicDecay = 0.55;
  static int harmonics = 4;
  static int lowestMidi = 36; // C2
  static int highestMidi = 88; // E6
  static bool maxOverOctaves = true;
  /// early. The defaults are the measured best, not a guess.
  /// trade for real music, and neither fold fixes the demo, whose bar grid starts about 0.6 s
  /// candidate fold gets the corpus roots to 100% but costs the seventh chords, which is a bad
  /// Which chroma runs. Measured over the corpus and the demo recording (tools/sweep.dart): the

  static bool candidateFold = false;
  /// labelled. Zero keeps every frame.
  /// harmony worth naming - a decay tail, a gap between strums - and are zeroed rather than
  /// Frames whose spectral energy is below this share of the file's median frame energy carry no

  static double chromaEnergyGate = 0.2;
  /// this share of the leading score for the bass to be the deciding evidence.
  /// Break a chord-versus-its-relative tie on the bass, and only there. The rival has to be within

  static bool relativeBassTieBreak = false;
  static double relativeTieBreakShare = 0.90;
  /// How many frames the tie-break moved, for the measurement harness.

  static int relativeBassFlips = 0;
  /// The runner-up period's strength as a share of the winner's, from the last analysis.

  double _tempoPeakRatio = 1.0;
  /// every frame as measured. A longer analysis window averages the same way, and this is cheaper.
  /// Smooth the chroma across this many frames either side before the templates read it. Zero keeps

  static int chromaSmooth = 0;
  /// envelope needs nothing above 5.5 kHz, and the chroma keeps the coarse (win, hop) pair.
  /// from a decimated copy of the audio at [onsetWin]/[onsetHop], which is cheap because an onset
  /// frequency resolution; the onset envelope wants a fine hop for timing. On, the onsets are taken
  /// Decouple the two stages that were fighting over one knob. The chroma wants a long window for

  static bool decoupledOnsets = true;
  /// back. Zero turns the rule off.
  /// same bar, is absorbed into its neighbours: one strum does not change the chord and change it
  /// A segment shorter than this many beats, sitting between two segments with the same chord in the

  static double flickerBeats = 1.0;
  static int onsetWin = 1024;
  static int onsetHop = 256;
  static int bassHighestMidi = 55; // G3: the register a chord's root lives in
  /// Measured on the rendered corpus: rewarding the bass and penalising a foreign bass note made
  /// things worse (51.1% root before, 48.5% after), because the chord built on the bass note is
  /// usually the one the chroma supports and the bass alone does not overturn it. Left at zero,
  /// with the code in place, so the next attempt starts from a measurement rather than a guess.
  static double bassBonus = 0.0;
  /// How much a chord loses when the lowest sounding note is not one of its own notes.

  static double bassPenalty = 0.0;
  /// root-position, and a slash costs an exact hit every time it is wrong about the bass.
  /// Whether an inversion is written as a slash chord. Off by default: the corpus labels are

  static bool slashChords = false;
  /// corpus 89.2% -> 85.9% exact, the Lieder corpus 29.2% -> 22.5%. Off until something earns it.
  /// templates. What the templates actually cost, with the tempo right: the plain strummed-guitar
  /// it scores 66.1% exact with the vocabulary off as well. So the gain was the tempo, not the
  /// 30.4% -> 66.1%. But that subset had been measured before the bar-grid fix; with the tempo right
  /// The first run looked like a win: on the sus/add9 subset the vocabulary lifted exact accuracy
  ///
  /// sus2, sus4, 6 and add9 as extra templates. Off, and the measurement is why.

  static bool wideVocabulary = false;
  /// chord at all. Null means the old behaviour: all twenty-four triads and their sevenths compete.
  /// guitarist than a right shape in the wrong key, and a template outside the key cannot be the
  /// held to that key's own chords. A wrong-but-diatonic chord is a far smaller error for a
  /// When the key is known - read from the chroma, or set by the player - the chord stage can be

  static int? keyConstraintRoot;
  static String? keyConstraintMode;
  /// The pitch classes of the constrained key, or null when nothing is constrained.

  static Set<int>? _keyPcs() {
    final root = keyConstraintRoot;
    final mode = keyConstraintMode;
    if (root == null || mode == null) return null;
    const major = [0, 2, 4, 5, 7, 9, 11];
    const minor = [0, 2, 3, 5, 7, 8, 10];
    final steps = mode == 'minor' ? minor : major;
    return {for (final st in steps) (root + st) % 12};
  }
  /// overtone is enough to turn a plain triad into a sus; 0.95 is the measured balance.
  /// How much of its score a rare chord (sus2, sus4, 6, add9) keeps. Without a prior one ringing

  static double rareChordPrior = 0.95;
  static double seventhWeight = 1.0;
  /// "C" where the seventh was only ringing.
  /// over the same range), which is the trade a player wants: a wrong "Cmaj7" is worse than a plain
  /// 72 segments) for many fewer invented ones (a plain triad printed as maj7 falls from 91 to 40
  /// root flat at 78.4-78.5% and the tempo untouched. Each step trades a few missed sevenths (67 ->
  /// 0.7 -> 54.4%, 0.85 -> 56.4%, 0.95 -> 57.5% (held-out player 44.4% / 46.6% / 48.3%), with the
  /// Measured on GuitarSet's 180 accompaniment takes against the instructed labels, full-chord exact:
  ///
  /// root's. Zero leaves the decoder's answer alone.
  /// Drop a seventh to its plain triad when the seventh's own chroma bin is below this share of the


  static double seventhDropRatio = 0.95;
  /// slower pulse is taken as the beat.
  /// How periodic the half-tempo pulse has to be, relative to the beat the tracker found, before the

  static double halfTempoRatio = 0.8;
  /// 90-file dev half: 48.9% / 55.6% / 54.4%), with full-chord exact 53.7% -> 54.4%. 0.45 stays.
  /// tempo within 4% of the instructed label: 0.6 -> 52.8%, 0.45 -> 58.9%, 0.35 -> 56.1% (the
  /// autocorrelation from choosing half the beat. Measured on GuitarSet's 180 accompaniment takes,
  /// mostly between 70 and 140, and a prior wide enough to be neutral does not stop the
  /// The tempo prior's centre, in BPM, and how wide it is in log space. A guitar accompaniment sits

  static double tempoPriorCentre = 110.0;
  static double tempoPriorSigma = 0.45;
  /// twelve doubled Lieder pieces sit between 36 and 56 BPM.
  /// slower than that could never be offered its own tempo as a candidate at all: seven of the
  /// The tempo range the autocorrelation searches. The old floor was 60 BPM, which meant a piece

  static double minBpm = 30.0;
  static double maxBpm = 200.0;
  /// How far two bars' average chroma have to differ before the harmony is called changed.

  static double barChangeThreshold = 0.06;
  /// here reads C/E as Em — which was 53% of the misses on the rendered corpus.
  /// chord has its third in the bass, and the templates only know root position, so a harsh penalty
  /// How much a chord keeps when its root is not the loudest note in the bar. A first-inversion

  static double rootPresenceBase = 0.65;
  /// not its first beat, so the first beat counts for less than the rest.
  /// late — the usual case when the grid is a little ahead of the music — owns the end of the bar,
  /// How the four beats of a bar are weighed when the bar decides its chord. A chord that arrives

  static double firstBeatWeight = 0.5;
  /// tracker finds beats, not bar lines; nothing in the signal says which of four beats is the one.
  /// Try all four downbeat phases and keep the one whose chord sequence is most stable. The beat

  static bool chooseBarPhase = true;

  List<Float64List>? _foldTable;
  int _foldWin = 0;
  int _foldVersion = -1;
  /// tuning knob between runs.
  /// Forget the cached harmonic table. Only the measurement harness calls this, after changing a

  static void resetTuning() {
    _tuningVersion++;
  }

  static int _tuningVersion = 0;
  /// lowest sounding note, and that is the cheapest evidence the twelve-bin chroma throws away.
  /// The loudest pitch class in the bass register, per frame: a chord's root is normally its

  List<Float64List> _bassFrames = const [];

  List<int> _bassPerBeat = const [];
  /// Whether the chord decoder weighs how long a chord has lasted.

  static bool chordDurationPrior = true;
  /// player unchanged at 73.3%, chords and beats flat. The re-ranking was discarding correct lags.
  /// GuitarSet's 180 accompaniment takes: tempo within 4% of the label 46.7% -> 51.1%, the held-out
  /// the autocorrelation's best lag under its prior and nothing re-opens the choice. Measured off on
  /// Whether the half-tempo candidate is offered to the grid comparison at all. Off, the tempo is

  static bool tempoSlowCandidate = false;
  /// leaves the boundaries where the decoder put them.
  /// decoder decides the chord sequence; the attack decides where the chord actually changes. Zero
  /// Snap each chord boundary to the nearest onset inside this window, when there is one. The

  static double boundarySnapWindow = 0.0;
  /// An onset counts as an attack when its envelope value is at least this share of the mean.

  static double onsetPeakRatio = 0.35;
  /// belongs to the chord change is the next one, not whichever is nearest in either direction.
  /// window. The boundaries were measured to sit about a quarter second EARLY, so the attack that
  /// When true the snap only looks forward: the first attack at or after the boundary inside the

  static bool boundarySnapForward = false;
  /// flicker is why no bar-scale signal could see the harmonic rhythm.
  /// flat 0.12 per change, which is what let the chord flicker every beat; on the Lieder corpus that
  /// What it costs to leave a chord that has lasted 1, 2, 3 and 4+ beats. The old decoder charged a

  static double switchCostOne = 0.30;
  static double switchCostTwo = 0.22;
  static double switchCostThree = 0.14;
  static double switchCostLong = 0.10;

  static const int _maxRun = 4;
}
