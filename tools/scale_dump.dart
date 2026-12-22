import 'package:awtar/theory/scales.dart';

void main() {
  for (final s in scales) {
    final notes = spelledNotesAr(s, 0).join(' · ');
    final notesEn = spelledDegrees(s, 0).map((d) => d.$2).join(' ');
    final steps = s.steps.map((n) => n == 1 ? 'ن' : (n == 2 ? 'ك' : '$n')).join(' ');
    print('${s.nameAr} (${s.nameEn}) من دو:');
    print('  نغمات: $notes   |   $notesEn');
    print('  خطوات: $steps   |   ${s.steps.join(' ')}');
  }
}
