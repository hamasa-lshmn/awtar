import '../l10n/strings.dart';
import '../models/song_analysis.dart';
import '../widgets/fretboard.dart' show kVoiceings;

/// A part the app suggests for one instrument.
///
/// Every part is a *suggestion*. It is derived from the analysed chart (key, tempo, bars,
/// chord per bar, sections) and, only where it exists, the transcribed melody. Nothing here
/// claims to be the original part, and where the melody is unknown the part says so instead
/// of inventing one.
enum Instrument { rhythmGuitar, leadGuitar, bass, oud, keyboard, percussion, vocals }

extension InstrumentLabel on Instrument {
  /// The id the language layer names this instrument by.
  String get id => switch (this) {
        Instrument.rhythmGuitar => 'rhythmGuitar',
        Instrument.leadGuitar => 'leadGuitar',
        Instrument.bass => 'bass',
        Instrument.oud => 'oud',
        Instrument.keyboard => 'keyboard',
        Instrument.percussion => 'percussion',
        Instrument.vocals => 'voice',
      };

  String label(Strings s) => s.instrumentName(id);
}

class PartEvent {
  const PartEvent({
    required this.start,
    required this.dur,
    required this.midi,
    this.label,
    this.source = 'derived',
  });

  final double start;
  final double dur;
  final List<int> midi;
  final String? label;

  /// 'melody' when it comes from the transcribed melody, 'derived' when the app worked it out
  /// from the chord and the scale.
  final String source;
}

class Part {
  Part({
    required this.instrument,
    required this.events,
    required this.notes,
    this.capo,
    this.extra,
  });

  final Instrument instrument;
  final List<PartEvent> events;
  final List<String> notes;
  final int? capo;
  final Map<String, String>? extra;

  bool get isSuggested => true;
}

class Arrangement {
  Arrangement({required this.song, required this.parts});
  final SongAnalysis song;
  final List<Part> parts;
}

// ---------------------------------------------------------------- music helpers

const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

int pitchClass(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  if (m == null) return 0;
  const map = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'Gb': 6, 'G': 7, 'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11};
  return map[m.group(1)!] ?? 0;
}

String quality(String chord) => chord.replaceFirst(RegExp(r'^[A-G][#b]?'), '');

List<int> chordTones(String chord) {
  final root = pitchClass(chord);
  final q = quality(chord);
  final intervals = switch (q) {
    'm' || 'm7' => [0, 3, 7, if (q == 'm7') 10],
    '7' => [0, 4, 7, 10],
    'maj7' => [0, 4, 7, 11],
    'dim' => [0, 3, 6],
    'sus4' => [0, 5, 7],
    _ => [0, 4, 7],
  };
  return intervals.map((i) => (root + i) % 12).toList();
}

List<int> scalePitchClasses(String keyName) {
  final root = pitchClass(keyName);
  final minor = keyName.toLowerCase().contains('minor');
  final steps = minor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11];
  return steps.map((s) => (root + s) % 12).toList();
}

/// Nearest pitch with a given class at or above [floor].
int nearestPitch(int pc, int floor) {
  var p = floor + ((pc - floor) % 12 + 12) % 12;
  return p;
}

// ---------------------------------------------------------------- guitar voicings

const _openMidi = [64, 59, 55, 50, 45, 40]; // e B G D A E

/// Pitches of a named chord's open voicing, low to high.
List<int> voicingPitches(String chord, {int capo = 0}) {
  final shape = kVoiceings[chord];
  if (shape == null) {
    // no open shape: build a close triad in the guitar's register instead of lying about a shape
    final root = pitchClass(chord);
    return chordTones(chord).map((pc) => nearestPitch(pc, 52 + ((root - 52) % 12 + 12) % 12)).toList()..sort();
  }
  final out = <int>[];
  for (var s = 0; s < 6; s++) {
    final fret = shape[s];
    if (fret == null) continue;
    out.add(_openMidi[s] + fret + capo);
  }
  out.sort();
  return out;
}

/// The capo (0..7) that lets the most chords of the song be played with open shapes.
/// Falls back to 0 when no capo helps.
int suggestCapo(List<Bar> bars) {
  var best = 0;
  var bestScore = -1;
  for (var capo = 0; capo <= 7; capo++) {
    var score = 0;
    for (final b in bars) {
      final shapeName = _transposeName(b.chord, -capo);
      if (kVoiceings.containsKey(shapeName)) score++;
    }
    if (score > bestScore) {
      bestScore = score;
      best = capo;
    }
  }
  return best;
}

/// The shape name a guitarist would finger at this capo (e.g. C with capo 2 → D shape).
String shapeNameFor(String chord, int capo) => _transposeName(chord, -capo);

String _transposeName(String chord, int semitones) {
  final pc = (pitchClass(chord) + semitones) % 12;
  final q = quality(chord);
  final name = _names[(pc + 12) % 12];
  // prefer the flat spelling that the voicing table uses
  const flats = {'C#': 'Db', 'D#': 'Eb', 'F#': 'Gb', 'G#': 'Ab', 'A#': 'Bb'};
  return (flats[name] ?? name) + q;
}

// ---------------------------------------------------------------- parts

class ArrangementBuilder {
  ArrangementBuilder({required this.song, this.melody, this.s = const StringsAr()});

  final SongAnalysis song;

  /// The words the parts are described in: the same builder serves both languages.
  final Strings s;

  /// Transcribed melody, when the app has one. Null means "not known", and the parts that
  /// depend on it will say so.
  final List<PartEvent>? melody;

  Arrangement build(Set<Instrument> instruments) {
    final parts = <Part>[];
    for (final i in instruments) {
      parts.add(switch (i) {
        Instrument.rhythmGuitar => _rhythmGuitar(),
        Instrument.leadGuitar => _leadGuitar(),
        Instrument.bass => _bass(),
        Instrument.oud => _oud(),
        Instrument.keyboard => _keyboard(),
        Instrument.percussion => _percussion(),
        Instrument.vocals => _vocals(),
      });
    }
    return Arrangement(song: song, parts: parts);
  }

  double get _beat => 60 / song.bpm;

  Part _rhythmGuitar() {
    final capo = suggestCapo(song.bars);
    final events = <PartEvent>[];
    for (final b in song.bars) {
      final shapeName = _transposeName(b.chord, -capo);
      final pitches = voicingPitches(kVoiceings.containsKey(shapeName) ? shapeName : b.chord, capo: kVoiceings.containsKey(shapeName) ? capo : 0);
      final start = b.start;
      final dur = b.end - b.start;
      // a strum pattern: on 1 and 3, plus an off-beat on the "and" of 2
      for (var hit = 0; hit < 3; hit++) {
        final t = start + (hit == 0 ? 0 : hit == 1 ? _beat * 2 : _beat * 3.5);
        if (t >= b.end) continue;
        events.add(PartEvent(start: t, dur: _beat * 0.9, midi: pitches, source: 'derived'));
      }
      // add the top two strings on the off-beat so the strum is not a block chord every time
      final last = events.last;
      if (last.midi.length > 2) {
        events[events.length - 1] = PartEvent(start: last.start, dur: last.dur, midi: last.midi.sublist(last.midi.length - 2), source: 'derived');
      }
    }
    return Part(
      instrument: Instrument.rhythmGuitar,
      events: events,
      capo: capo,
      notes: [
        s.arrangeProposal,
        capo > 0 ? s.arrangeCapoOn(capo) : s.arrangeCapoOff,
        s.arrangeKeyboardRegister,
      ],
    );
  }

  Part _leadGuitar() {
    final events = <PartEvent>[];
    final notes = <String>[s.arrangeProposal];
    final mel = melody;
    if (mel != null && mel.isNotEmpty) {
      for (final n in mel) {
        final p = n.midi.first;
        // keep it inside a comfortable position: C3..C5
        var midi = p;
        while (midi < 48) {
          midi += 12;
        }
        while (midi > 72) {
          midi -= 12;
        }
        events.add(PartEvent(start: n.start, dur: n.dur, midi: [midi], source: 'melody'));
      }
      notes.add(s.arrangeMelodyFromTake);
    } else {
      notes.add(s.arrangeLeadNoMelody);
      final scale = scalePitchClasses(song.key);
      for (final b in song.bars) {
        final tones = chordTones(b.chord);
        final beats = [0.0, 1.0, 2.0, 3.0];
        for (var i = 0; i < beats.length; i++) {
          final t = b.start + beats[i] * _beat;
          if (t >= b.end) continue;
          final pc = i == 0 ? tones.first : (i == 3 ? scale[(scale.indexOf(tones.first) + 1) % scale.length] : tones[i % tones.length]);
          final midi = nearestPitch(pc, 52);
          events.add(PartEvent(start: t, dur: _beat * 0.9, midi: [midi], source: 'derived'));
        }
      }
    }
    return Part(instrument: Instrument.leadGuitar, events: events, notes: notes);
  }

  Part _bass() {
    final events = <PartEvent>[];
    for (var i = 0; i < song.bars.length; i++) {
      final b = song.bars[i];
      final rootPc = chordTones(b.chord).first;
      final root = nearestPitch(rootPc, 28); // E1..D#2
      final fifth = nearestPitch((rootPc + 7) % 12, 28);
      events.add(PartEvent(start: b.start, dur: _beat * 1.8, midi: [root], source: 'derived'));
      events.add(PartEvent(start: b.start + 2 * _beat, dur: _beat * 1.6, midi: [fifth], source: 'derived'));
      // walking approach into the next bar's root: a semitone or a scale step away
      final next = song.bars[(i + 1) % song.bars.length];
      final nextRoot = nearestPitch(chordTones(next.chord).first, 28);
      final approach = nextRoot - 1 >= 28 ? nextRoot - 1 : nextRoot + 2;
      final t = b.end - _beat;
      if (t > b.start + 2 * _beat) {
        events.add(PartEvent(start: t, dur: _beat * 0.9, midi: [approach], source: 'derived'));
      }
    }
    return Part(
      instrument: Instrument.bass,
      events: events,
      notes: [s.arrangeProposal, s.arrangeBassPattern],
    );
  }

  Part _oud() {
    final events = <PartEvent>[];
    final notes = <String>[s.arrangeProposal, s.arrangeOudTuning];
    final mel = melody;
    if (mel != null && mel.isNotEmpty) {
      for (final n in mel) {
        var midi = n.midi.first;
        while (midi < 36) {
          midi += 12;
        }
        while (midi > 72) {
          midi -= 12;
        }
        events.add(PartEvent(start: n.start, dur: n.dur, midi: [midi], source: 'melody'));
      }
      notes.add(s.arrangeOudMelodyMoved);
    } else {
      // the key analysis names a maqam only when the shipped data has one, so a name here means known
      final hasMaqam = song.maqam.isNotEmpty;
      notes.add(hasMaqam ? s.arrangeOudApprox : s.arrangeOudChordOnly);
      for (final b in song.bars) {
        final tones = chordTones(b.chord);
        for (var i = 0; i < 4; i++) {
          final t = b.start + i * _beat;
          if (t >= b.end) continue;
          final pc = tones[i % tones.length];
          final midi = nearestPitch(pc, 45);
          events.add(PartEvent(start: t, dur: _beat * 0.9, midi: [midi], source: 'derived'));
        }
      }
    }
    return Part(instrument: Instrument.oud, events: events, notes: notes);
  }

  Part _keyboard() {
    final events = <PartEvent>[];
    for (final b in song.bars) {
      final tones = chordTones(b.chord);
      // a pad in the register the guitar leaves free: C4..C5
      final pitches = tones.map((pc) => nearestPitch(pc, 60)).toList()..sort();
      events.add(PartEvent(start: b.start, dur: b.end - b.start, midi: pitches, source: 'derived'));
    }
    return Part(
      instrument: Instrument.keyboard,
      events: events,
      notes: [s.arrangeProposal, s.arrangePadRegister],
    );
  }

  Part _percussion() {
    final events = <PartEvent>[];
    for (final b in song.bars) {
      final section = song.sections.where((s) => b.start >= s.start && b.start < s.end).firstOrNull;
      final busy = section != null && song.sections.length > 1 && section.label != song.sections.first.label;
      for (var beat = 0; beat < 4; beat++) {
        final t = b.start + beat * _beat;
        if (t >= b.end) continue;
        if (beat == 0 || beat == 2) {
          events.add(PartEvent(start: t, dur: 0.12, midi: [36], label: 'kick', source: 'derived'));
        }
        if (beat == 1 || beat == 3) {
          events.add(PartEvent(start: t, dur: 0.12, midi: [38], label: 'snare', source: 'derived'));
        }
        events.add(PartEvent(start: t, dur: 0.06, midi: [42], label: 'hat', source: 'derived'));
        events.add(PartEvent(start: t + _beat / 2, dur: 0.06, midi: [42], label: 'hat', source: 'derived'));
        if (busy && beat == 3) {
          events.add(PartEvent(start: t + _beat * 0.75, dur: 0.1, midi: [38], label: 'snare', source: 'derived'));
        }
      }
    }
    return Part(
      instrument: Instrument.percussion,
      events: events,
      notes: [s.arrangeProposal, s.arrangeDrumPattern],
    );
  }

  Part _vocals() {
    final notes = <String>[s.arrangeProposal];
    final events = <PartEvent>[];
    for (final s in song.sections) {
      events.add(PartEvent(start: s.start, dur: s.end - s.start, midi: const [], label: s.label, source: 'derived'));
    }
    final mel = melody;
    if (mel != null && mel.isNotEmpty) {
      final lo = mel.map((e) => e.midi.first).reduce((a, b) => a < b ? a : b);
      final hi = mel.map((e) => e.midi.first).reduce((a, b) => a > b ? a : b);
      const comfortableLo = 50; // D3
      const comfortableHi = 69; // A4
      var shift = 0;
      if (lo < comfortableLo) shift = comfortableLo - lo;
      if (hi + shift > comfortableHi) shift = comfortableHi - hi;
      notes.add(shift == 0 ? s.arrangeVoiceFits : s.arrangeVoiceShift(shift.abs(), shift > 0));
    } else {
      notes.add(s.arrangeVoiceNoMelody);
    }
    return Part(instrument: Instrument.vocals, events: events, notes: notes);
  }
}
