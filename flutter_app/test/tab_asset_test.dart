import 'package:awtar/models/melody_tab.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the demo tab asset carries the uncertain flag', () async {
    final tab = await MelodyTab.loadAsset('assets/demo/mono_tab.json');
    expect(tab.notes, isNotEmpty);
    expect(tab.uncertainCount, greaterThan(0));
  });
}
