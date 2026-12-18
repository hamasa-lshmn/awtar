// Capo check: a song full of barre chords, before and after.
// Run with: dart run tools/capo_check.dart
import '../flutter_app/lib/tab/capo.dart';

void main() {
  // a song in F: F, Bb, C, Dm, Gm — every one of them a barre shape in open position
  const chords = ['F', 'Bb', 'C', 'Dm', 'Gm', 'F'];
  print('SONG: ${chords.join(' ')}');
  print('');
  print('capo | shapes                     | open | barre');
  print('-----+----------------------------+------+------');
  for (var capo = 0; capo <= 7; capo++) {
    final shapes = chords.map((c) => shapeFor(c, capo)).toList();
    final open = shapes.where((s) => !needsBarre(s)).length;
    print('${capo.toString().padLeft(4)} | ${shapes.join(' ').padRight(26)} | ${open.toString().padLeft(4)} | ${(shapes.length - open).toString().padLeft(5)}');
  }
  final best = suggestCapoFor(chords);
  print('');
  print('BEFORE (capo 0): ${chords.map((c) => '$c${needsBarre(c) ? "*" : ""}').join(' ')}   (* = barre)');
  print('AFTER  (capo ${best.capo}): ${best.shapes.map((s) => '$s${needsBarre(s) ? "*" : ""}').join(' ')}');
  print('sounding stays: ${best.sounding.join(' ')}');
  print('barre shapes: ${best.barreCount} (was ${chords.where(needsBarre).length})');
}
