import 'package:flutter/material.dart';

import 'screens/launch_screen.dart';
import 'screens/home_screen.dart';
import 'screens/reference_screen.dart';
import 'screens/long_song_demo.dart';
import 'models/envelope.dart';
import 'models/melody_tab.dart';
import 'models/song_analysis.dart';
import 'screens/band_screen.dart';
import 'screens/ear_screen.dart';
import 'screens/song_screen.dart';
import 'theory/keys.dart';

// Awtar: the musician notebook. Paper, ink, one pencil red.
void main() => runApp(const AwtarApp());

class AwtarApp extends StatelessWidget {
  const AwtarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أوتار',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFC0412B)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F2E7),
      ),
      home: const _Root(),
    );
  }
}

/// Launch draws the six strings and writes the title, then the sheet opens in place of a
/// standard route push: the sheet's staff lines continue from the strings that were just drawn.
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _launched = false;
  static const _start = String.fromEnvironment('AWTAR_START');
  static const _key = String.fromEnvironment('AWTAR_KEY', defaultValue: '9:minor');

  @override
  Widget build(BuildContext context) {
    if (!_launched) {
      return LaunchScreen(onDone: () => setState(() => _launched = true));
    }
    // deterministic start screens, so a screenshot opens the screen it is meant to show instead
    // of relying on a synthetic tap landing in the right place:
    //   --dart-define=AWTAR_START=reference  the maqam and scale reference
    //   --dart-define=AWTAR_START=song       the demo sheet
    //   --dart-define=AWTAR_START=key        the demo sheet with the key sheet already open
    if (_start == 'reference') return const ReferenceScreen();
    if (_start == 'song') return const SongScreen();
    if (_start == 'split') {
      return SongScreen(initialSong: splitDemoSong(), initialEnvelope: longDemoEnvelope());
    }
    if (_start == 'long') {
      return SongScreen(initialSong: longDemoSong(), initialEnvelope: longDemoEnvelope());
    }
    if (_start == 'key') return const SongScreen(openKeySheetOnStart: true);
    if (_start == 'songpractice') return const SongScreen(openPracticeOnStart: true);
    if (_start == 'songpicker') {
      return const SongScreen(openPracticeOnStart: true, openChordPickerOnStart: true);
    }
    if (_start == 'tabaudio') return const MonoTabDemo();
    if (_start == 'ear') return const EarScreen();
    if (_start == 'band') return const BandScreen();
    if (_start == 'pdfpreview') return const BandScreen(openPdfOnStart: true);
    // AWTAR_KEY=9:minor reads the demo in A natural minor, so the degrees can be seen in a still
    final parts = _key.split(':');
    if (_start == 'songminor' && parts.length == 2) {
      final root = int.tryParse(parts[0]);
      if (root != null) {
        return SongScreen(initialKey: KeyOverride(root: root, modeId: parts[1]));
      }
    }
    return const HomeScreen();
  }
}

/// The monophonic demo: a real single line, analysed and transcribed by the app's own code, with
/// the tab panel on. Used by AWTAR_START=tabaudio so a still shows the panel on real output.
class MonoTabDemo extends StatefulWidget {
  const MonoTabDemo({super.key});

  @override
  State<MonoTabDemo> createState() => _MonoTabDemoState();
}

class _MonoTabDemoState extends State<MonoTabDemo> {
  SongAnalysis? _song;
  MelodyTab? _tab;
  Envelope? _env;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      SongAnalysis.loadAsset('assets/demo/mono_analysis.json'),
      MelodyTab.loadAsset('assets/demo/mono_tab.json'),
      Envelope.loadAsset('assets/demo/envelope.json'),
    ]);
    if (!mounted) return;
    setState(() {
      _song = results[0] as SongAnalysis;
      _tab = results[1] as MelodyTab;
      _env = results[2] as Envelope;
    });
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    final tab = _tab;
    if (song == null || tab == null) {
      return const ColoredBox(color: kPaper, child: SizedBox.expand());
    }
    return SongScreen(
      initialSong: song,
      initialEnvelope: _env,
      initialTab: tab.isSingleLine ? tab : null,
    );
  }
}
