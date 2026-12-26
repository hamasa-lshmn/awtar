import 'package:xml/xml.dart';

import 'tab.dart';

/// A parsed score: the notes of one part, in seconds, ready for the tab assigner.
class ParsedScore {
  ParsedScore({
    required this.partName,
    required this.notes,
    required this.bpm,
    required this.divisions,
    this.warnings = const [],
  });

  final String partName;
  final List<Note> notes;
  final double bpm;
  final int divisions;
  final List<String> warnings;
}

/// Why a score could not be read. The words belong to the language on screen, so this carries the
/// case and the one value the sentence needs.
enum ParseErrorKind { badXml, wrongRoot, noNotes, badMidi, smpte, noNotesMidi, notAScore, picture, zipEmpty, failed }

class ParseException implements Exception {
  ParseException(this.kind, {this.value = ''});
  final ParseErrorKind kind;
  final String value;
  @override
  String toString() => '$kind $value';
}

const _step = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};

/// MusicXML (score-partwise) -> notes. Ported from js/musicxml.js: divisions, tempo, chords,
/// rests, grace notes, ties, and the first part with notes in it.
ParsedScore parseMusicXml(String xmlText) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xmlText);
  } catch (e) {
    throw ParseException(ParseErrorKind.badXml);
  }
  final root = doc.rootElement;
  if (root.name.local != 'score-partwise') {
    throw ParseException(ParseErrorKind.wrongRoot, value: root.name.local);
  }

  final partNames = <String, String>{};
  for (final sp in root.findAllElements('score-part')) {
    final id = sp.getAttribute('id') ?? '';
    final name = sp.findElements('part-name').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '');
    partNames[id] = name.isEmpty ? id : name;
  }

  double? tempo;
  var best = <Note>[];
  var bestName = '';
  var bestDivisions = 1;

  for (final part in root.findElements('part')) {
    final id = part.getAttribute('id') ?? '';
    var divisions = 1;
    var time = 0;
    var lastStart = 0;
    final raw = <_RawNote>[];

    for (final measure in part.findElements('measure')) {
      for (final el in measure.childElements) {
        if (el.name.local == 'attributes') {
          final d = el.findElements('divisions').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '');
          if (d.isNotEmpty) divisions = int.tryParse(d) ?? divisions;
        }
        if (el.name.local == 'direction' || el.name.local == 'sound') {
          final sound = el.name.local == 'sound' ? el : el.findElements('sound').firstOrNull;
          final t = sound?.getAttribute('tempo');
          if (t != null && tempo == null) tempo = double.tryParse(t);
        }
        if (el.name.local != 'note') continue;
        final durDiv = int.tryParse(el.findElements('duration').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '0')) ?? 0;
        final isChord = el.findElements('chord').isNotEmpty;
        final isRest = el.findElements('rest').isNotEmpty;
        final isGrace = el.findElements('grace').isNotEmpty;
        final startDiv = isChord ? lastStart : time;
        if (!isChord) {
          lastStart = time;
          time += durDiv;
        }
        if (isRest || isGrace) continue;
        final pitch = el.findElements('pitch').firstOrNull;
        if (pitch == null) continue;
        final step = pitch.findElements('step').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => 'C');
        final alter = double.tryParse(pitch.findElements('alter').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '0')) ?? 0;
        final octave = int.tryParse(pitch.findElements('octave').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '4')) ?? 4;
        final midi = (octave + 1) * 12 + (_step[step] ?? 0) + alter.round();
        final voice = el.findElements('voice').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '1');
        final staff = el.findElements('staff').map((e) => e.innerText.trim()).firstWhere((s) => true, orElse: () => '1');
        final ties = el.findElements('tie').map((t) => t.getAttribute('type') ?? '').toList();
        raw.add(_RawNote(
          startDiv: startDiv,
          durDiv: durDiv,
          midi: midi,
          voice: voice,
          staff: staff,
          tieStart: ties.contains('start'),
          tieStop: ties.contains('stop'),
        ));
      }
    }

    // merge tied notes into one longer note
    final merged = <_RawNote>[];
    for (final n in raw) {
      _RawNote? prev;
      for (final m in merged) {
        if (m.midi == n.midi && m.voice == n.voice && m.staff == n.staff && n.tieStop && (m.startDiv + m.durDiv - n.startDiv).abs() <= 1) {
          prev = m;
          break;
        }
      }
      if (prev != null) {
        prev.durDiv += n.durDiv;
        prev.tieStart = n.tieStart;
        continue;
      }
      merged.add(n);
    }

    final bpm = tempo ?? 100;
    final beatSeconds = 60 / bpm;
    final notes = merged
        .map((n) => Note(
              start: (n.startDiv / divisions) * beatSeconds,
              dur: ((n.durDiv / divisions) * beatSeconds).clamp(0.02, 10.0),
              midi: n.midi,
            ))
        .toList();

    if (notes.length > best.length) {
      best = notes;
      bestName = partNames[id] ?? id;
      bestDivisions = divisions;
    }
  }

  if (best.isEmpty) throw ParseException(ParseErrorKind.noNotes);
  return ParsedScore(partName: bestName, notes: best, bpm: tempo ?? 100, divisions: bestDivisions);
}

class _RawNote {
  _RawNote({
    required this.startDiv,
    required this.durDiv,
    required this.midi,
    required this.voice,
    required this.staff,
    required this.tieStart,
    required this.tieStop,
  });
  int startDiv;
  int durDiv;
  final int midi;
  final String voice;
  final String staff;
  bool tieStart;
  final bool tieStop;
}

/// Standard MIDI File -> notes. Handles format 0 and 1, tempo meta events, note on/off and
/// running status. Enough for a chart; it does not interpret controllers or pitch bends.
ParsedScore parseMidi(List<int> bytes) {
  if (bytes.length < 14 || String.fromCharCodes(bytes.sublist(0, 4)) != 'MThd') {
    throw ParseException(ParseErrorKind.badMidi);
  }
  int read16(int i) => (bytes[i] << 8) | bytes[i + 1];
  int read32(int i) => (bytes[i] << 24) | (bytes[i + 1] << 16) | (bytes[i + 2] << 8) | bytes[i + 3];

  final headerLen = read32(4);
  final format = read16(8);
  final trackCount = read16(10);
  final division = read16(12);
  if (division & 0x8000 != 0) throw ParseException(ParseErrorKind.smpte);
  final ticksPerQuarter = division;

  var pos = 8 + headerLen;
  var tempoUs = 500000; // 120 BPM
  final notes = <Note>[];
  final partName = StringBuffer();

  for (var t = 0; t < trackCount && pos + 8 <= bytes.length; t++) {
    final trackLen = read32(pos + 4);
    var p = pos + 8;
    final end = (p + trackLen).clamp(0, bytes.length);
    var tick = 0;
    var runningStatus = 0;
    final active = <int, List<int>>{}; // midi -> [startTick]

    while (p < end) {
      // variable-length delta time
      var delta = 0;
      while (p < end) {
        final b = bytes[p++];
        delta = (delta << 7) | (b & 0x7F);
        if (b & 0x80 == 0) break;
      }
      tick += delta;
      if (p >= end) break;
      var status = bytes[p];
      if (status & 0x80 != 0) {
        p++;
        if (status < 0xF0) runningStatus = status;
      } else {
        status = runningStatus;
      }
      if (status == 0xFF) {
        final type = bytes[p++];
        var len = 0;
        while (p < end) {
          final b = bytes[p++];
          len = (len << 7) | (b & 0x7F);
          if (b & 0x80 == 0) break;
        }
        if (type == 0x51 && len == 3 && p + 3 <= end) {
          tempoUs = (bytes[p] << 16) | (bytes[p + 1] << 8) | bytes[p + 2];
        } else if (type == 0x03 && len > 0 && p + len <= end) {
          partName.write(String.fromCharCodes(bytes.sublist(p, p + len)));
        }
        p += len;
        continue;
      }
      if (status == 0xF0 || status == 0xF7) {
        var len = 0;
        while (p < end) {
          final b = bytes[p++];
          len = (len << 7) | (b & 0x7F);
          if (b & 0x80 == 0) break;
        }
        p += len;
        continue;
      }
      final kind = status & 0xF0;
      if (kind == 0x90 || kind == 0x80) {
        if (p + 1 >= end) break;
        final midi = bytes[p];
        final velocity = bytes[p + 1];
        p += 2;
        if (kind == 0x90 && velocity > 0) {
          active.putIfAbsent(midi, () => []).add(tick);
        } else {
          final starts = active[midi];
          if (starts != null && starts.isNotEmpty) {
            final startTick = starts.removeAt(0);
            final secsPerQuarter = tempoUs / 1e6;
            final start = startTick / ticksPerQuarter * secsPerQuarter;
            final dur = (tick - startTick) / ticksPerQuarter * secsPerQuarter;
            notes.add(Note(start: start, dur: dur.clamp(0.03, 10.0), midi: midi));
          }
        }
      } else if (kind == 0xC0 || kind == 0xD0) {
        p += 1;
      } else {
        p += 2;
      }
    }
    pos += 8 + trackLen;
  }

  if (notes.isEmpty) throw ParseException(ParseErrorKind.noNotesMidi);
  notes.sort((a, b) => a.start.compareTo(b.start));
  final bpm = 60e6 / tempoUs;
  return ParsedScore(
    partName: partName.isEmpty ? 'MIDI' : partName.toString(),
    notes: notes,
    bpm: bpm,
    divisions: ticksPerQuarter,
  );
}

/// Guess the format from the file's own bytes first, then the extension. The extension alone is
/// not trusted, because a picked file can arrive with a mangled name.
ParsedScore parseScore({required List<int> bytes, required String fileName}) {
  if (bytes.length >= 4 && String.fromCharCodes(bytes.sublist(0, 4)) == 'MThd') {
    return parseMidi(bytes);
  }
  final head = String.fromCharCodes(bytes.take(200).toList());
  if (head.contains('<?xml') || head.contains('<score-partwise') || head.contains('<score-timewise')) {
    return parseMusicXml(String.fromCharCodes(bytes));
  }
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.mid') || lower.endsWith('.midi')) return parseMidi(bytes);
  if (lower.endsWith('.xml') || lower.endsWith('.musicxml')) return parseMusicXml(String.fromCharCodes(bytes));
  throw ParseException(ParseErrorKind.notAScore);
}
