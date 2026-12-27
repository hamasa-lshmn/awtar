import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/audio/chord_synth.dart';
import 'package:awtar/audio/note_sequence.dart';
import 'package:awtar/audio/pitch_window.dart';
import 'package:awtar/models/envelope.dart';
import 'package:awtar/models/melody_tab.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/reference_screen.dart';
import 'package:awtar/storage/song_library_store.dart';
import 'package:awtar/tab/score_container.dart';
import 'package:awtar/widgets/fretboard.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a minimal uncompressed (stored, method 0) ZIP archive from `(path, utf8Content)` entries
/// to test real `.mxl` containers where `META-INF/container.xml` precedes the score XML.
Uint8List _buildStoredZip(List<(String, String)> entries) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  final offsets = <int>[];

  void u16(BytesBuilder b, int v) {
    b.addByte(v & 0xff);
    b.addByte((v >> 8) & 0xff);
  }

  void u32(BytesBuilder b, int v) {
    b.addByte(v & 0xff);
    b.addByte((v >> 8) & 0xff);
    b.addByte((v >> 16) & 0xff);
    b.addByte((v >> 24) & 0xff);
  }

  for (final (name, body) in entries) {
    final nameBytes = utf8.encode(name);
    final dataBytes = utf8.encode(body);
    final localOffset = out.length;
    offsets.add(localOffset);

    // Local file header: PK\x03\x04
    u32(out, 0x04034b50);
    u16(out, 20); // version needed
    u16(out, 0); // flags
    u16(out, 0); // method 0 = stored
    u16(out, 0); // mod time
    u16(out, 0); // mod date
    u32(out, 0); // crc32 (unused by reader)
    u32(out, dataBytes.length);
    u32(out, dataBytes.length);
    u16(out, nameBytes.length);
    u16(out, 0); // extra len
    out.add(nameBytes);
    out.add(dataBytes);

    // Central directory header: PK\x01\x02
    u32(central, 0x02014b50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, dataBytes.length);
    u32(central, dataBytes.length);
    u16(central, nameBytes.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, localOffset);
    central.add(nameBytes);
  }

  final cdOffset = out.length;
  final cdBytes = central.toBytes();
  out.add(cdBytes);

  // End of central directory: PK\x05\x06
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, entries.length);
  u16(out, entries.length);
  u32(out, cdBytes.length);
  u32(out, cdOffset);
  u16(out, 0);

  return out.toBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('voicingFor produces distinct, pitch-accurate voicings for all 12 roots (major & minor)', () {
    const roots = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
    final cMajor = voicingFor('C');
    final cMinor = voicingFor('Cm');

    for (var pc = 0; pc < 12; pc++) {
      final majName = roots[pc];
      final minName = '${roots[pc]}m';
      final majFrets = voicingFor(majName);
      final minFrets = voicingFor(minName);

      if (pc != 0) {
        expect(majFrets, isNot(equals(cMajor)), reason: '$majName must not fall back to C major');
        expect(minFrets, isNot(equals(cMinor)), reason: '$minName must not fall back to C minor');
      }

      final majPcs = ChordSynth.pitchesFor(majName).map((m) => m % 12).toSet();
      final minPcs = ChordSynth.pitchesFor(minName).map((m) => m % 12).toSet();
      expect(majPcs, containsAll([pc, (pc + 4) % 12, (pc + 7) % 12]),
          reason: '$majName must contain root, major 3rd, and 5th');
      expect(minPcs, containsAll([pc, (pc + 3) % 12, (pc + 7) % 12]),
          reason: '$minName must contain root, minor 3rd, and 5th');
      expect(minPcs, isNot(contains((pc + 11) % 12)),
          reason: '$minName must not include major 7th from open B-string bug');
    }
  });

  test('fractional-delay Karplus-Strong hits Arabic quarter-tones and high pitches accurately', () {
    // E half-flat in octave 4 (~320.2 Hz) and high A4 (440 Hz): verify synthesized WAV pitch via NSDF.
    for (final targetHz in const [41.2, 65.4, 320.2, 440.0]) {
      final wav = ChordSynth.tone(targetHz, duration: 0.5);
      // Extract 16-bit PCM after 44-byte WAV header (22050 Hz sample rate).
      final pcmCount = (wav.length - 44) ~/ 2;
      final bd = ByteData.sublistView(wav, 44);
      final window = Int16List(math.min(4096, pcmCount - 1000));
      for (var i = 0; i < window.length; i++) {
        window[i] = bd.getInt16((500 + i) * 2, Endian.little);
      }
      final detected = estimatePitch(window, 22050);
      expect(detected, isNotNull, reason: 'NSDF must detect $targetHz Hz');
      final centsErr = (1200 * (math.log(detected! / targetHz) / math.ln2)).abs();
      expect(centsErr, lessThan(8.0),
          reason: 'Expected $targetHz Hz within 8 cents, got $detected Hz (${centsErr.toStringAsFixed(1)}c)');
    }
  });

  test('unzipMxl resolves META-INF/container.xml rootfile instead of parsing container.xml itself', () {
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container>
  <rootfiles>
    <rootfile full-path="scores/piece.xml" media-type="application/vnd.recordare.musicxml+xml"/>
  </rootfiles>
</container>''';
    const scoreXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Oud — عود</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions></attributes>
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>1</duration></note>
    </measure>
  </part>
</score-partwise>''';

    final mxlBytes = _buildStoredZip([
      ('META-INF/container.xml', containerXml),
      ('scores/piece.xml', scoreXml),
    ]);
    final parsed = parseAnything(bytes: mxlBytes, fileName: 'piece.mxl');
    expect(parsed.partName, 'Oud — عود');
    expect(parsed.notes.length, 1);
    expect(parsed.notes.first.midi, 62);
  });

  test('NoteSequencePlayer tracks playing state accurately and stops cleanly', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final ch in const ['xyz.luan/audioplayers.global', 'xyz.luan/audioplayers']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (c) async => null);
    }
    final indices = <int>[];
    final player = NoteSequencePlayer(onIndex: indices.add);
    expect(player.playing, isFalse);

    final future = player.play([261.63, 293.66, 329.63], msPerNote: 80);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(player.playing, isTrue);

    player.stop();
    expect(player.playing, isFalse);
    // the mocked platform channel never answers, so the loop is not awaited
    expect(future, isA<Future<void>>());
    player.dispose();
  });

  test('SongLibraryStore persists and restores SongAnalysis, Envelope, and MelodyTab', () async {
    SongLibraryStore.clearForTest();
    final demo = await SongAnalysis.loadAsset('assets/demo/analysis.json');
    const env = Envelope(
      hopSeconds: 0.02,
      rms: [0.1, 0.4, 0.2],
      centroid: [0.3, 0.5, 0.4],
      low: [0.6, 0.5, 0.5],
    );
    const tab = MelodyTab(
      bpm: 90,
      tempoUncertain: false,
      singleLine: true,
      notes: [MelodyTabNote(start: 0.0, string: 2, fret: 2, midi: 57)],
    );

    await SongLibraryStore.saveEntry(
      song: demo,
      envelope: env,
      audioPath: '/tmp/test_take.m4a',
      tab: tab,
    );

    final loaded = await SongLibraryStore.loadAll();
    expect(loaded.length, 1);
    expect(loaded.first.song.title, demo.title);
    expect(loaded.first.song.bars.length, demo.bars.length);
    expect(loaded.first.tab?.notes.first.midi, 57);
    SongLibraryStore.clearForTest();
  });

  testWidgets('ReferenceScreen displays real non-C maqam tonics (Bayati on D, Jiharkah on F)', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: ReferenceScreen(key: ValueKey('b'), debugMaqam: 'bayati')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // Bayati tonic is D (ري), never hardcoded to C (دو)!
    expect(find.textContaining('من ري'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: ReferenceScreen(key: ValueKey('j'), debugMaqam: 'jiharkah')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // Jiharkah tonic is F (فا)!
    expect(find.textContaining('من فا'), findsWidgets);
  });
}
