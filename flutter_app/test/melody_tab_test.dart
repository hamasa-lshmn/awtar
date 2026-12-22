import 'package:awtar/models/melody_tab.dart';
import 'package:flutter_test/flutter_test.dart';

MelodyTabNote note({required bool certain}) =>
    MelodyTabNote(start: 0, string: 1, fret: 3, midi: 55, onsetCertain: certain);

void main() {
  test('a note read from an asset without the flag counts as certain', () {
    final n = MelodyTabNote.fromJson({'start': 1.0, 'string': 2, 'fret': 3, 'midi': 55});
    expect(n.onsetCertain, isTrue);
  });

  test('the flag survives the asset round trip', () {
    final n = MelodyTabNote.fromJson(
        {'start': 1.0, 'string': 2, 'fret': 3, 'midi': 55, 'onsetCertain': false});
    expect(n.onsetCertain, isFalse);
  });

  test('the caveat counts the notes whose start is a guess', () {
    MelodyTab tab(List<MelodyTabNote> notes, {bool tempoUncertain = false}) => MelodyTab(
          bpm: 90,
          notes: notes,
          tempoUncertain: tempoUncertain,
          singleLine: true,
        );

    expect(tabCaveat(tab([note(certain: true), note(certain: true)])),
        'نغمة ورا نغمة من التسجيل، مش نسخة من التوزيع');
    expect(tabCaveat(tab([note(certain: true), note(certain: false)])),
        contains('نغمة واحدة مش متأكدين'));
    expect(tabCaveat(tab([note(certain: false), note(certain: false)])),
        contains('نغمتين'));
    expect(
        tabCaveat(tab([
          for (var i = 0; i < 3; i++) note(certain: false),
        ])),
        contains('3 نغمات مش متأكدين'));
    // the tempo caveat is still said, and the count is added to it
    expect(tabCaveat(tab([note(certain: false)], tempoUncertain: true)),
        allOf(contains('الوزن مش متأكد'), contains('مش متأكدين')));
  });
}
