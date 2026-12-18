// Local check of the tab port: run with `dart run tools/tab_check.dart`
import '../flutter_app/lib/tab/tab.dart';

void main() {
  // a C major scale up the B string, one note per sixteenth at 100 BPM
  final notes = <Note>[];
  const scale = [60, 62, 64, 65, 67, 69, 71, 72, 72, 71, 69, 67, 65, 64, 62, 60];
  for (var i = 0; i < scale.length; i++) {
    notes.add(Note(start: i * 0.15, dur: 0.15, midi: scale[i]));
  }
  for (final id in ['guitar', 'dropd', 'bass', 'oud']) {
    final tab = buildTab(notes, id, bpm: 100);
    print('--- $id: ${tab.bars} bars, ${tab.noteCount} notes placed, ${tab.unplaced.length} unplaced');
    print(renderTabText(tab));
  }
}
