import 'dart:convert';
import 'dart:math' as math;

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

/// MusicXML (score-partwise) -> notes. Handles per-measure active `<divisions>`, `<backup>` and
/// `<forward>` for multi-voice/grand-staff scores, tempo, chords, rests, grace notes, ties, and
/// selects the part with the most notes.
ParsedScore parseMusicXml(String xmlText) {
  final cleaned = xmlText.startsWith('\uFEFF') ? xmlText.substring(1) : xmlText;
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(cleaned);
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
    final name = sp
        .findElements('part-name')
        .map((e) => e.innerText.trim())
        .firstWhere((s) => true, orElse: () => '');
    partNames[id] = name.isEmpty ? id : name;
  }

  double? tempo;
  var best = <Note>[];
  var bestName = '';
  var bestDivisions = 1;

  for (final part in root.findElements('part')) {
    final id = part.getAttribute('id') ?? '';
    var divisions = 1;
    var timeBeats = 0.0;
    var lastStartBeats = 0.0;
    final raw = <_RawNote>[];

    for (final measure in part.findElements('measure')) {
      final measureStartBeats = timeBeats;
      var measureMaxBeats = timeBeats;
      for (final el in measure.childElements) {
        final tag = el.name.local;
        if (tag == 'attributes') {
          final d = el
              .findElements('divisions')
              .map((e) => e.innerText.trim())
              .firstWhere((s) => true, orElse: () => '');
          if (d.isNotEmpty) {
            final parsed = int.tryParse(d);
            if (parsed != null && parsed > 0) divisions = parsed;
          }
          continue;
        }
        if (tag == 'direction' || tag == 'sound') {
          final sound = tag == 'sound' ? el : el.findElements('sound').firstOrNull;
          final t = sound?.getAttribute('tempo');
          if (t != null && tempo == null) {
            final parsed = double.tryParse(t);
            if (parsed != null && parsed > 0) tempo = parsed;
          }
          continue;
        }
        if (tag == 'backup') {
          final durDiv = int.tryParse(el
                  .findElements('duration')
                  .map((e) => e.innerText.trim())
                  .firstWhere((s) => true, orElse: () => '0')) ??
              0;
          timeBeats = math.max(measureStartBeats, timeBeats - durDiv / divisions);
          lastStartBeats = timeBeats;
          continue;
        }
        if (tag == 'forward') {
          final durDiv = int.tryParse(el
                  .findElements('duration')
                  .map((e) => e.innerText.trim())
                  .firstWhere((s) => true, orElse: () => '0')) ??
              0;
          lastStartBeats = timeBeats;
          timeBeats += durDiv / divisions;
          if (timeBeats > measureMaxBeats) measureMaxBeats = timeBeats;
          continue;
        }
        if (tag != 'note') continue;

        final isGrace = el.findElements('grace').isNotEmpty;
        if (isGrace) continue;

        final durDiv = int.tryParse(el
                .findElements('duration')
                .map((e) => e.innerText.trim())
                .firstWhere((s) => true, orElse: () => '0')) ??
            0;
        final durBeats = durDiv / divisions;
        final isChord = el.findElements('chord').isNotEmpty;
        final isRest = el.findElements('rest').isNotEmpty;
        final startBeats = isChord ? lastStartBeats : timeBeats;
        if (!isChord) {
          lastStartBeats = timeBeats;
          timeBeats += durBeats;
          if (timeBeats > measureMaxBeats) measureMaxBeats = timeBeats;
        }
        if (isRest) continue;

        final pitch = el.findElements('pitch').firstOrNull;
        if (pitch == null) continue;
        final step = pitch
            .findElements('step')
            .map((e) => e.innerText.trim())
            .firstWhere((s) => true, orElse: () => 'C');
        final alter = double.tryParse(pitch
                .findElements('alter')
                .map((e) => e.innerText.trim())
                .firstWhere((s) => true, orElse: () => '0')) ??
            0;
        final octave = int.tryParse(pitch
                .findElements('octave')
                .map((e) => e.innerText.trim())
                .firstWhere((s) => true, orElse: () => '4')) ??
            4;
        final midi = (octave + 1) * 12 + (_step[step] ?? 0) + alter.round();
        final voice = el
            .findElements('voice')
            .map((e) => e.innerText.trim())
            .firstWhere((s) => true, orElse: () => '1');
        final staff = el
            .findElements('staff')
            .map((e) => e.innerText.trim())
            .firstWhere((s) => true, orElse: () => '1');
        final ties =
            el.findElements('tie').map((t) => t.getAttribute('type') ?? '').toList();
        raw.add(_RawNote(
          startBeats: startBeats,
          durBeats: durBeats,
          midi: midi,
          voice: voice,
          staff: staff,
          tieStart: ties.contains('start'),
          tieStop: ties.contains('stop'),
        ));
      }
      // Advance to the end of the longest voice in this measure so the next measure aligns.
      timeBeats = measureMaxBeats;
      lastStartBeats = timeBeats;
    }

    // Merge tied notes into one longer note (matching beat positions within tolerance).
    final merged = <_RawNote>[];
    for (final n in raw) {
      _RawNote? prev;
      if (n.tieStop) {
        for (var i = merged.length - 1; i >= 0; i--) {
          final m = merged[i];
          if (m.midi == n.midi &&
              m.voice == n.voice &&
              m.staff == n.staff &&
              (m.startBeats + m.durBeats - n.startBeats).abs() <= 1e-3) {
            prev = m;
            break;
          }
        }
      }
      if (prev != null) {
        prev.durBeats += n.durBeats;
        prev.tieStart = n.tieStart;
        continue;
      }
      merged.add(n);
    }

    final bpm = (tempo != null && tempo > 0) ? tempo : 100.0;
    final beatSeconds = 60.0 / bpm;
    final notes = merged
        .map((n) => Note(
              start: n.startBeats * beatSeconds,
              dur: (n.durBeats * beatSeconds).clamp(0.02, 10.0),
              midi: n.midi,
            ))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    if (notes.length > best.length) {
      best = notes;
      bestName = partNames[id] ?? id;
      bestDivisions = divisions;
    }
  }

  if (best.isEmpty) throw ParseException(ParseErrorKind.noNotes);
  return ParsedScore(
    partName: bestName,
    notes: best,
    bpm: (tempo != null && tempo > 0) ? tempo : 100.0,
    divisions: bestDivisions,
  );
}

class _RawNote {
  _RawNote({
    required this.startBeats,
    required this.durBeats,
    required this.midi,
    required this.voice,
    required this.staff,
    required this.tieStart,
    required this.tieStop,
  });
  double startBeats;
  double durBeats;
  final int midi;
  final String voice;
  final String staff;
  bool tieStart;
  final bool tieStop;
}

/// Standard MIDI File -> notes. Handles format 0 and 1, a full multi-track tempo map, running
/// status, per-(channel, midi) note tracking, and skips Channel 10 percussion.
ParsedScore parseMidi(List<int> bytes) {
  if (bytes.length < 14 || String.fromCharCodes(bytes.sublist(0, 4)) != 'MThd') {
    throw ParseException(ParseErrorKind.badMidi);
  }
  int read16(int i) => (bytes[i] << 8) | bytes[i + 1];
  int read32(int i) =>
      (bytes[i] << 24) | (bytes[i + 1] << 16) | (bytes[i + 2] << 8) | bytes[i + 3];

  final headerLen = read32(4);
  if (headerLen < 6 || 8 + headerLen > bytes.length) {
    throw ParseException(ParseErrorKind.badMidi);
  }
  final trackCount = read16(10);
  final division = read16(12);
  if (division & 0x8000 != 0) throw ParseException(ParseErrorKind.smpte);
  final ticksPerQuarter = division;
  if (ticksPerQuarter == 0) throw ParseException(ParseErrorKind.badMidi);

  var pos = 8 + headerLen;
  final tempoEvents = <({int tick, int tempoUs})>[];
  final rawNotes = <({int startTick, int endTick, int midi})>[];
  final partName = StringBuffer();

  for (var t = 0; t < trackCount && pos + 8 <= bytes.length; t++) {
    final trackLen = read32(pos + 4);
    var p = pos + 8;
    final end = (p + trackLen).clamp(0, bytes.length);
    var tick = 0;
    var runningStatus = 0;
    final active = <int, List<int>>{}; // (channel << 8 | midi) -> [startTick]

    while (p < end) {
      // Variable-length delta time.
      var delta = 0;
      for (var nBytes = 0; nBytes < 4 && p < end; nBytes++) {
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
        if (runningStatus == 0) break;
        status = runningStatus;
      }
      if (status == 0xFF) {
        if (p >= end) break;
        final type = bytes[p++];
        var len = 0;
        for (var nBytes = 0; nBytes < 4 && p < end; nBytes++) {
          final b = bytes[p++];
          len = (len << 7) | (b & 0x7F);
          if (b & 0x80 == 0) break;
        }
        if (p + len > end) break;
        if (type == 0x51 && len == 3) {
          final tempoUs = (bytes[p] << 16) | (bytes[p + 1] << 8) | bytes[p + 2];
          if (tempoUs > 0) tempoEvents.add((tick: tick, tempoUs: tempoUs));
        } else if (type == 0x03 && len > 0) {
          final name = utf8.decode(bytes.sublist(p, p + len), allowMalformed: true).trim();
          if (name.isNotEmpty) {
            if (partName.isNotEmpty) partName.write(' · ');
            partName.write(name);
          }
        }
        p += len;
        continue;
      }
      if (status == 0xF0 || status == 0xF7) {
        var len = 0;
        for (var nBytes = 0; nBytes < 4 && p < end; nBytes++) {
          final b = bytes[p++];
          len = (len << 7) | (b & 0x7F);
          if (b & 0x80 == 0) break;
        }
        if (p + len > end) break;
        p += len;
        continue;
      }
      final kind = status & 0xF0;
      final channel = status & 0x0F;
      if (kind == 0x90 || kind == 0x80) {
        if (p + 2 > end) break;
        final midi = bytes[p];
        final velocity = bytes[p + 1];
        p += 2;
        // Skip General MIDI Channel 10 percussion (0-indexed channel 9).
        if (channel == 9) continue;
        final key = (channel << 8) | midi;
        if (kind == 0x90 && velocity > 0) {
          active.putIfAbsent(key, () => []).add(tick);
        } else {
          final starts = active[key];
          if (starts != null && starts.isNotEmpty) {
            final startTick = starts.removeAt(0);
            rawNotes.add((startTick: startTick, endTick: tick, midi: midi));
          }
        }
      } else if (kind == 0xC0 || kind == 0xD0) {
        if (p + 1 > end) break;
        p += 1;
      } else if (kind == 0xA0 || kind == 0xB0 || kind == 0xE0) {
        if (p + 2 > end) break;
        p += 2;
      } else {
        break;
      }
    }
    pos += 8 + trackLen;
  }

  if (rawNotes.isEmpty) throw ParseException(ParseErrorKind.noNotesMidi);

  // Build piecewise-linear tempo map across all tracks.
  tempoEvents.sort((a, b) => a.tick.compareTo(b.tick));
  final tempoSegs = <({int tick, int tempoUs, double startSec})>[];
  var curTick = 0;
  var curTempoUs = 500000; // 120 BPM default
  var curSec = 0.0;
  tempoSegs.add((tick: 0, tempoUs: curTempoUs, startSec: 0.0));
  for (final ev in tempoEvents) {
    if (ev.tick == 0) {
      curTempoUs = ev.tempoUs;
      tempoSegs[0] = (tick: 0, tempoUs: curTempoUs, startSec: 0.0);
    } else if (ev.tick > curTick) {
      curSec += (ev.tick - curTick) / ticksPerQuarter * (curTempoUs / 1e6);
      curTick = ev.tick;
      curTempoUs = ev.tempoUs;
      tempoSegs.add((tick: curTick, tempoUs: curTempoUs, startSec: curSec));
    } else {
      curTempoUs = ev.tempoUs;
      tempoSegs[tempoSegs.length - 1] =
          (tick: curTick, tempoUs: curTempoUs, startSec: curSec);
    }
  }

  double tickToSec(int targetTick) {
    var seg = tempoSegs.first;
    for (var i = 1; i < tempoSegs.length; i++) {
      if (tempoSegs[i].tick <= targetTick) {
        seg = tempoSegs[i];
      } else {
        break;
      }
    }
    return seg.startSec +
        (targetTick - seg.tick) / ticksPerQuarter * (seg.tempoUs / 1e6);
  }

  final notes = <Note>[
    for (final rn in rawNotes)
      Note(
        start: tickToSec(rn.startTick),
        dur: (tickToSec(rn.endTick) - tickToSec(rn.startTick)).clamp(0.03, 10.0),
        midi: rn.midi,
      ),
  ]..sort((a, b) => a.start.compareTo(b.start));

  final bpm = 60e6 / tempoSegs.first.tempoUs;
  return ParsedScore(
    partName: partName.isEmpty ? 'MIDI' : partName.toString(),
    notes: notes,
    bpm: bpm,
    divisions: ticksPerQuarter,
  );
}

String _decodeXmlBytes(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  return text.startsWith('\uFEFF') ? text.substring(1) : text;
}

/// Guess the format from the file's own bytes first, then the extension. The extension alone is
/// not trusted, because a picked file can arrive with a mangled name.
ParsedScore parseScore({required List<int> bytes, required String fileName}) {
  if (bytes.length >= 4 && String.fromCharCodes(bytes.sublist(0, 4)) == 'MThd') {
    return parseMidi(bytes);
  }
  final head = _decodeXmlBytes(bytes.take(256).toList());
  if (head.contains('<?xml') ||
      head.contains('<score-partwise') ||
      head.contains('<score-timewise')) {
    return parseMusicXml(_decodeXmlBytes(bytes));
  }
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.mid') || lower.endsWith('.midi')) return parseMidi(bytes);
  if (lower.endsWith('.xml') || lower.endsWith('.musicxml')) {
    return parseMusicXml(_decodeXmlBytes(bytes));
  }
  throw ParseException(ParseErrorKind.notAScore);
}
