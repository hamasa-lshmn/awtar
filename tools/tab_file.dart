// Compare our tab output with a published ASCII tab, on the same MusicXML file.
// Run with: dart run tools/tab_file.dart <file.musicxml> [tuning]
import 'dart:io';

import '../flutter_app/lib/tab/score_parser.dart';
import '../flutter_app/lib/tab/tab.dart';

void main(List<String> args) {
  final path = args.first;
  final tuning = args.length > 1 ? args[1] : 'guitar';
  final bytes = File(path).readAsBytesSync();
  final score = parseScore(bytes: bytes, fileName: path.split('/').last);
  final tab = buildTab(score.notes, tuning, bpm: score.bpm);
  print('part: ${score.partName}  bpm: ${score.bpm.toStringAsFixed(1)}  notes: ${score.notes.length}  '
      'bars: ${tab.bars}  placed: ${tab.noteCount}  unplaced: ${tab.unplaced.length}');
  print('');
  print(renderTabText(tab));
}
