import 'dart:convert';

import 'package:awtar/models/song_analysis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses the precomputed demo analysis and bands confidence', () {
    const raw = '''
    {
      "id": "demo",
      "title": "ديمو",
      "duration": 23.3,
      "bpm": 90.5,
      "tempoStable": true,
      "tempoConfidence": 0.7,
      "beats": [0.0, 0.66, 1.33],
      "bars": [
        {"index": 1, "start": 0.0, "end": 2.66, "chord": "C", "confidence": 0.66},
        {"index": 2, "start": 2.66, "end": 5.33, "chord": "G", "confidence": 0.51},
        {"index": 3, "start": 5.33, "end": 8.0, "chord": "Am", "confidence": 0.31}
      ],
      "key": {"name": "C major", "confidence": "medium", "scaleNotes": ["C","D","E","F","G","A","B"]},
      "sections": [{"label": "A", "start": 0.0, "end": 23.3}],
      "maqam": [{"ar": "عجم", "en": "Ajam", "tonic": "C", "score": 0.94}],
      "note": "precomputed"
    }
    ''';
    final song = SongAnalysis.fromJson(jsonDecode(raw) as Map<String, dynamic>);

    expect(song.bars.length, 3);
    expect(song.bpm, 90.5);
    expect(song.key, 'C major');
    expect(song.bars[0].band, ConfidenceBand.sure);
    expect(song.bars[1].band, ConfidenceBand.unsure);
    expect(song.bars[2].band, ConfidenceBand.guessing);
    expect(song.barAt(3.0)?.chord, 'G');
    expect(song.barAt(99)?.chord, 'Am');
    expect(song.maqam.first.tonic, 'C');
  });
}
