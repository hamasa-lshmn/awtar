import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'analysis/analyse_with_tab.dart';
import 'analysis/pipeline.dart' show decodeWav;
import 'analysis/to_song.dart';
import 'l10n/strings.dart';
import 'models/envelope.dart';
import 'models/melody_tab.dart';
import 'models/song_analysis.dart';
import 'screens/analyse_screen.dart';
import 'screens/band_screen.dart';
import 'screens/ear_screen.dart';
import 'screens/home_screen.dart';
import 'screens/launch_screen.dart';
import 'screens/long_song_demo.dart';
import 'screens/reference_screen.dart';
import 'screens/song_screen.dart';
import 'screens/tab_screen.dart';
import 'screens/tuner_screen.dart';
import 'theme/palette.dart';
import 'theory/keys.dart';

void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    const fonts = <(String, String)>[
      ('Amiri', 'assets/fonts/OFL-Amiri.txt'),
      ('IBM Plex Sans Arabic', 'assets/fonts/OFL-IBMPlexSansArabic.txt'),
      ('JetBrains Mono', 'assets/fonts/OFL-JetBrainsMono.txt'),
    ];
    for (final (name, asset) in fonts) {
      try {
        final text = await rootBundle.loadString(asset);
        yield LicenseEntryWithLineBreaks(<String>[name], text);
      } catch (_) {}
    }
  });
}

// Awtar: the musician notebook. Paper, ink, one pencil red.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  runApp(const ProviderScope(child: AwtarApp()));
}

class AwtarApp extends StatefulWidget {
  const AwtarApp({super.key});

  @override
  State<AwtarApp> createState() => _AwtarAppState();
}

class _AwtarAppState extends State<AwtarApp> {
  LanguageController? _language;
  PaletteController? _palette;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // the language is read before the first screen: a switch that changes on the second frame
    // would show the app in one language and then flip it
    final controller = await LanguageController.load();
    final palette = await PaletteController.load();
    // a still of the dark ground before the switch is tapped: ?dark=1, or AWTAR_DARK=1 at build
    final darkAsked = const String.fromEnvironment('AWTAR_DARK') == '1' ||
        (kIsWeb && Uri.base.queryParameters['dark'] == '1');
    if (darkAsked && palette.mode != AppBrightness.dark) {
      await palette.set(AppBrightness.dark);
    }
    // the colours are read all over the tree by name, not through context, so the whole app is
    // rebuilt when the mode changes rather than each widget watching for it
    palette.addListener(() {
      if (mounted) setState(() {});
    });
    // a still of the English tree before the switch is in the app: AWTAR_LANG=en
    const forced = String.fromEnvironment('AWTAR_LANG');
    if (forced == 'en') await controller.set(AppLang.en);
    if (!mounted) return;
    setState(() {
      _language = controller;
      _palette = palette;
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = _language;
    final palette = _palette;
    if (language == null || palette == null) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(color: Color(0xFFF7F2E7)),
      );
    }
    return ThemeScope(
      controller: palette,
      child: L10n(
        controller: language,
        child: Builder(builder: (context) => _buildApp(context)),
      ),
    );
  }

  Widget _buildApp(BuildContext context) {
    final strings = L10n.of(context);
    return MaterialApp(
      title: strings.appName,
      // the whole tree turns with the language, not one screen at a time
      builder: (context, child) => Directionality(
        textDirection: L10n.directionOf(context),
        child: child ?? const SizedBox.shrink(),
      ),
      debugShowCheckedModeBanner: false,
      // The Arabic face is the app's default, not a per-widget choice: any Text that does not name
      // a family used to fall through to Roboto, which has no Arabic, so Android substituted its
      // own Naskh and the screen carried two Arabic typefaces at two weights.
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Palette.accent,
          brightness: Palette.isDark ? Brightness.dark : Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: Palette.paper,
        fontFamily: 'PlexArabic',
        // Arabic sits lower than Latin at the same size and its diacritics need room above and
        // below: 1.6 opens the line without opening the layout.
        textTheme: const TextTheme(
          bodyLarge: TextStyle(height: 1.6, letterSpacing: 0),
          bodyMedium: TextStyle(height: 1.6, letterSpacing: 0),
          bodySmall: TextStyle(height: 1.55, letterSpacing: 0),
          titleLarge: TextStyle(height: 1.4, letterSpacing: 0),
          titleMedium: TextStyle(height: 1.45, letterSpacing: 0),
          labelLarge: TextStyle(height: 1.4, letterSpacing: 0),
        ),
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
  // A build can fix the start screen with --dart-define, and the web build also accepts
  // ?start=... so one build can be photographed in every state instead of rebuilt for each.
  static const _definedStart = String.fromEnvironment('AWTAR_START');
  static const _definedKey = String.fromEnvironment('AWTAR_KEY');
  static String get _start => _definedStart.isNotEmpty
      ? _definedStart
      : (kIsWeb ? (Uri.base.queryParameters['start'] ?? '') : '');
  static String get _key => _definedKey.isNotEmpty
      ? _definedKey
      : (kIsWeb ? (Uri.base.queryParameters['key'] ?? '9:minor') : '9:minor');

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
      return SongScreen(
          initialSong: splitDemoSong(), initialEnvelope: longDemoEnvelope());
    }
    if (_start == 'long') {
      return SongScreen(
          initialSong: longDemoSong(), initialEnvelope: longDemoEnvelope());
    }
    if (_start == 'key') return const SongScreen(openKeySheetOnStart: true);
    if (_start == 'songpractice')
      return const SongScreen(openPracticeOnStart: true);
    if (_start == 'songpicker') {
      return const SongScreen(
          openPracticeOnStart: true, openChordPickerOnStart: true);
    }
    if (_start == 'tabaudio') return const MonoTabDemo();
    if (_start == 'ear') return const EarScreen();
    if (_start == 'earanswered') return const EarScreen(debugAnswered: true);
    if (_start == 'earmiss') {
      return const EarScreen(
          startLevel: 2, debugMisses: {'مسافة 5': 4, 'الثالثة الكبيرة': 2});
    }
    if (_start == 'tabsheet') return const TabScreen(debugSample: true);
    if (_start == 'analysetab') return const AnalyseTabDemo();
    if (_start == 'band') return const BandScreen();
    if (_start == 'pdfpreview') return const BandScreen(openPdfOnStart: true);
    if (_start == 'pdf2')
      return const BandScreen(openPdfOnStart: true, debugPdfPage: 1);
    if (_start == 'pdf3')
      return const BandScreen(openPdfOnStart: true, debugPdfPage: 2);
    if (_start == 'pdf4')
      return const BandScreen(openPdfOnStart: true, debugPdfPage: 3);
    if (_start == 'bandloading') return const BandScreen(holdMelody: true);
    if (_start == 'tuner') return const TunerScreen();
    if (_start == 'tunernote') return const TunerScreen(debugHz: 111.4);
    if (_start == 'referencelit') return const ReferenceScreen(debugLit: 3);
    if (_start == 'maqamlit')
      return const ReferenceScreen(debugMaqam: 'bayati');
    if (_start == 'analyserunning')
      return const AnalyseScreen(debugStage: 'analysing');
    if (_start == 'analysefailed')
      return const AnalyseScreen(debugStage: 'failed');
    if (_start == 'launch') return LaunchScreen(onDone: () {});
    if (_start == 'fontprobe') return const _FontProbe();
    if (_start.length == 4 && _start.startsWith('ear')) {
      final n = int.tryParse(_start.substring(3));
      if (n != null && n >= 1 && n <= 5) return EarScreen(startLevel: n);
    }
    if (_start == 'gridwarning') {
      // the sheet when the analysis is unsure of the grid: a forced state of the demo song, for the
      // still that shows the sentence in place
      return const SongScreen(gridConfidenceOverride: 0.2);
    }
    if (_start == 'grid') {
      // the demo on a grid the player set: bars twice as long, first downbeat two beats in
      return const SongScreen(initialBeatsPerBar: 8, initialDownbeat: 2);
    }
    if (_start == 'keyapplied') {
      // the demo read as C minor with the correction on: the chords and the shapes both change
      return const SongScreen(
          initialKey: KeyOverride(root: 0, modeId: 'minor', correct: true));
    }
    if (_start == 'keymaqam') {
      return const SongScreen(
        openKeySheetOnStart: true,
        initialKey: KeyOverride(root: 9, modeId: 'bayati'),
      );
    }
    // AWTAR_KEY=9:minor reads the demo in A natural minor, so the degrees can be seen in a still
    final parts = _key.split(':');
    if (_start == 'songminor' && parts.length == 2) {
      final root = int.tryParse(parts[0]);
      if (root != null) {
        return SongScreen(
            initialKey: KeyOverride(root: root, modeId: parts[1]));
      }
    }
    return const HomeScreen();
  }
}

/// The analyse flow's own pipeline on a bundled take, ending in the sheet it would open.
///
/// Not a mock: the asset is decoded, analysed and read for a tab by the same function the phone's
/// analyse isolate calls, and the sheet is the one the analyse screen pushes.
class AnalyseTabDemo extends StatefulWidget {
  const AnalyseTabDemo({super.key});

  @override
  State<AnalyseTabDemo> createState() => _AnalyseTabDemoState();
}

class _AnalyseTabDemoState extends State<AnalyseTabDemo> {
  SongAnalysis? _song;
  Envelope? _env;
  MelodyTab? _tab;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await rootBundle.load('assets/demo/mono.wav');
    final pcm = decodeWav(data.buffer.asUint8List());
    if (pcm == null || !mounted) return;
    final out = analyseWithTab(pcm);
    if (!mounted) return;
    setState(() {
      _song = toSongAnalysis(out.result, title: 'خط واحد من الملف');
      _env = toEnvelope(out.result);
      final tabJson = out.tab;
      _tab = tabJson == null ? null : MelodyTab.fromJson(tabJson);
    });
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    if (song == null) return ColoredBox(color: kPaper, child: SizedBox.expand());
    return SongScreen(
      initialSong: song,
      initialEnvelope: _env,
      initialTab: _tab,
      initialTabOffered: _tab != null,
    );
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
      return ColoredBox(color: kPaper, child: SizedBox.expand());
    }
    return SongScreen(
      initialSong: song,
      initialEnvelope: _env,
      initialTab: tab.isSingleLine ? tab : null,
    );
  }
}

/// The same digits through every face the app sets numbers in, so which face shapes them as
/// Arabic-Indic is a thing you look at instead of a thing you guess.
class _FontProbe extends StatelessWidget {
  const _FontProbe();

  @override
  Widget build(BuildContext context) {
    const sample = '0 1 8 10 111.4 +22';
    const paper = Color(0xFFF7F3EA);
    const ink = Color(0xFF1A1A1A);
    const soft = Color(0xFF8A8375);
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final face in const ['Amiri', 'PlexArabic', 'TabMono'])
                for (final size in const [14.0, 28.0])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$face ${size.toInt()}',
                            style: const TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 9,
                                color: soft)),
                        Text(sample,
                            style: TextStyle(
                                fontFamily: face, fontSize: size, color: ink)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
