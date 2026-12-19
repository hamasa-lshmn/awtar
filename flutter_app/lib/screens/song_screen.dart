import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../audio/chord_synth.dart';
import '../tab/capo.dart';
import 'analyse_screen.dart';
import 'tuner_screen.dart';
import '../models/envelope.dart';
import '../models/song_analysis.dart';
import '../storage/song_key_store.dart';
import '../theory/keys.dart';
import '../theory/scales.dart' show scales;
import 'key_sheet.dart';
import '../widgets/fretboard.dart';

// The musician's notebook: warm paper, ink, one pencil accent.
const kPaper = Color(0xFFF7F2E7);
const kInk = Color(0xFF191612);
const kInkSoft = Color(0xFF6B6154);
const kRule = Color(0xFFD8CEBD);
const kAccent = Color(0xFFC0412B);

class SongScreen extends StatefulWidget {
  const SongScreen({
    super.key,
    this.revealOnStart = true,
    this.initialSong,
    this.initialEnvelope,
    this.audioPath,
    this.openKeySheetOnStart = false,
    this.initialKey,
  });

  final bool revealOnStart;

  /// An analysed file, when the screen is opened from the analyser. Null means the demo asset.
  final SongAnalysis? initialSong;
  final Envelope? initialEnvelope;

  /// Path to the audio file on the device. Null means the bundled demo clip.
  final String? audioPath;

  /// Open the key sheet as soon as the song is loaded. Used by the deterministic screenshot start
  /// (AWTAR_START=key), never by a player.
  final bool openKeySheetOnStart;

  /// A key to read the song in from the first frame. Only the screenshot start (AWTAR_KEY) sets it.
  final KeyOverride? initialKey;

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> with TickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _chordPlayer = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  late final Ticker _ticker;
  late final AnimationController _reveal;
  late final AnimationController _landing;

  SongAnalysis? _song;
  Envelope? _env;
  Object? _error;

  double _position = 0;
  double _smoothRms = 0;
  double _smoothCentroid = 0;
  double _kick = 0;
  int _tappedBar = -1;
  double _tappedAt = -1;
  String _lastChord = '';
  int _fps = 0;
  int _framesThisSecond = 0;
  double _fpsWindowStart = 0;
  double _lastTick = 0;
  bool _playing = false;
  bool _started = false;
  int _capo = 0;
  int _page = 0;
  final PageController _pageCtrl = PageController();

  /// The player's key/maqam override, the mode it resolves to, and the song as it is drawn once
  /// the override is applied. All three are null until the player overrides something.
  KeyOverride? _keyOverride;
  SongAnalysis? _display;
  DetectedKey? _detected;
  List<Map<String, dynamic>>? _maqamat;

  @override
  void initState() {
    super.initState();
    _reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    _landing = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    _ticker = createTicker(_onTick)..start();
    _posSub = _player.onPositionChanged.listen((d) => _position = d.inMicroseconds / 1e6);
    _load();
  }

  Future<void> _load() async {
    if (widget.initialSong != null && widget.initialEnvelope != null) {
      setState(() {
        _song = widget.initialSong;
        _env = widget.initialEnvelope;
      });
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
      return;
    }
    try {
      final results = await Future.wait([
        SongAnalysis.loadAsset('assets/demo/analysis.json'),
        Envelope.loadAsset('assets/demo/envelope.json'),
      ]);
      if (!mounted) return;
      setState(() {
        _song = results[0] as SongAnalysis;
        _env = results[1] as Envelope;
      });
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  // ---------------------------------------------------------------- key / maqam override

  List<Mode> get _allModes => [
        for (final s in scales) Mode.fromScale(s),
        for (final m in _maqamat ?? const <Map<String, dynamic>>[]) Mode.fromMaqam(m),
      ];

  Mode? _modeById(String id) {
    for (final m in _allModes) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> _loadMaqamData() async {
    if (_maqamat != null) return;
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      _maqamat = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      _maqamat = const [];
    }
  }

  /// Bring back the key this song was last read in, if the player set one.
  Future<void> _restoreKey() async {
    final song = _song;
    if (song == null) return;
    final detected = DetectedKey.parse(song.key);
    await _loadMaqamData();
    final stored = widget.initialKey ?? await SongKeyStore.load(song);
    final mode = stored == null ? null : _modeById(stored.modeId);
    if (!mounted) return;
    setState(() {
      _detected = detected;
      if (stored != null && mode != null) {
        _keyOverride = stored;
        _display = _applyKeyTo(song, mode, stored.root, correct: stored.correct);
      }
    });
    if (widget.openKeySheetOnStart) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted) await _chooseKey();
    }
  }

  /// The same song, renamed through the chosen mode: every bar gets its new chord name and the
  /// degree of the mode it sits on. The tab follows because it is drawn from these names.
  SongAnalysis _applyKeyTo(SongAnalysis song, Mode mode, int root, {bool correct = false}) {
    final keyed = applyKey([for (final b in song.bars) b.chord], mode, root, correct: correct);
    return song.copyWith(
      key: keyed.label,
      bars: [
        for (var i = 0; i < song.bars.length; i++)
          song.bars[i].copyWith(chord: keyed.bars[i].chord, degree: keyed.bars[i].degree),
      ],
    );
  }

  Future<void> _chooseKey() async {
    final song = _song;
    final detected = _detected ?? (song == null ? null : DetectedKey.parse(song.key));
    if (song == null || detected == null) return;
    await _loadMaqamData();
    if (!mounted) return;
    final choice = await showKeySheet(
      context,
      detected: detected,
      chords: [for (final b in song.bars) b.chord],
      current: _keyOverride,
    );
    if (choice == null || !mounted) return;
    final chosen = choice.override;
    if (chosen == null) {
      setState(() {
        _keyOverride = null;
        _display = null;
      });
      await SongKeyStore.save(song, null);
      return;
    }
    final mode = _modeById(chosen.modeId);
    if (mode == null) return;
    setState(() {
      _keyOverride = chosen;
      _display = _applyKeyTo(song, mode, chosen.root, correct: chosen.correct);
    });
    await SongKeyStore.save(song, chosen);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _ticker.dispose();
    _pageCtrl.dispose();
    _reveal.dispose();
    _landing.dispose();
    _player.dispose();
    _chordPlayer.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    final path = widget.audioPath;
    final source = path == null ? AssetSource('demo/demo.m4a') : DeviceFileSource(path);
    if (!_started) {
      // start where the playhead is, so a tap on a bar starts from that bar
      await _player.play(source, position: Duration(milliseconds: (_position * 1000).round()));
      _started = true;
    } else {
      await _player.resume();
    }
    if (mounted) setState(() => _playing = true);
  }

  Future<void> _seek(double seconds) async {
    final song = _song;
    if (song == null) return;
    final target = seconds.clamp(0.0, song.duration);
    try {
      await _player.seek(Duration(milliseconds: (target * 1000).round()));
    } catch (_) {
      // a player that refuses a seek must not break the screen
    }
    if (mounted) setState(() => _position = target);
  }

  Future<void> _playBar(int index) async {
    final song = _song;
    if (song == null || index < 0 || index >= song.bars.length) return;
    final bar = song.bars[index];
    setState(() {
      _tappedBar = index;
      _tappedAt = _position;
    });
    // the strum says what the chord is; the seek puts the music where he pointed
    try {
      await _chordPlayer.stop();
      await _chordPlayer.play(BytesSource(ChordSynth.strum(bar.chord)), volume: 0.9);
    } catch (_) {
      // a device that refuses audio must not break the screen
    }
    await _seek(bar.start);
    if (!_playing) await _toggle();
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _tappedBar == index) setState(() => _tappedBar = -1);
    });
  }

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    final dt = _lastTick == 0 ? 0.016 : (now - _lastTick).clamp(0.001, 0.1);
    _lastTick = now;

    _framesThisSecond++;
    if (now - _fpsWindowStart >= 1.0) {
      _fps = _framesThisSecond;
      _framesThisSecond = 0;
      _fpsWindowStart = now;
    }

    var pos = _position;
    if (_playing) {
      pos += dt;
      final dur = _song?.duration ?? 0;
      if (dur > 0 && pos > dur) {
        pos = dur;
        _playing = false;
      }
    }
    final env = _env;
    if (env != null) {
      final target = env.rmsAt(pos);
      _smoothRms += (target - _smoothRms) * math.min(1, dt * 18);
      _smoothCentroid += (env.centroidAt(pos) - _smoothCentroid) * math.min(1, dt * 6);
      // an onset (this frame louder than the recent average) is a pluck: kick the strings
      final attack = math.max(0.0, target - _smoothRms);
      _kick = math.max(_kick * (1 - dt * 6), attack * 3.2);
    }
    final chordNow = _song?.barAt(pos)?.chord ?? '';
    if (chordNow.isNotEmpty && chordNow != _lastChord) {
      _lastChord = chordNow;
      _landing.forward(from: 0);
    }
    final song = _song;
    if (song != null && _playing && song.bars.isNotEmpty) {
      final idx = song.bars.indexWhere((b) => pos >= b.start && pos < b.end);
      if (idx >= 0) {
        final target = idx ~/ SheetPainter.barsPerPage;
        if (target != _page) {
          _page = target;
          if (_pageCtrl.hasClients) {
            _pageCtrl.animateToPage(target,
                duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
          }
        }
      }
    }
    if (mounted) setState(() => _position = pos);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final song = _display ?? _song;
    final env = _env;

    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: _error != null
              ? Center(child: Text('مش قادر أحمّل التحليل: $_error', style: const TextStyle(color: kInkSoft)))
              : song == null || env == null
                  ? const Center(child: CircularProgressIndicator(color: kInk))
                  : AnimatedBuilder(
                      animation: Listenable.merge([_reveal, _landing]),
                      builder: (context, _) {
                        final reveal = reduceMotion ? 1.0 : Curves.easeOutCubic.transform(_reveal.value);
                        return _Notebook(
                          song: song,
                          position: _position,
                          rms: _smoothRms,
                          kick: _kick,
                          centroid: _smoothCentroid,
                          reveal: reveal,
                          landing: reduceMotion ? 1.0 : Curves.easeOutBack.transform(_landing.value),
                          playing: _playing,
                          fps: _fps,
                          onToggle: _toggle,
                          tappedBar: _tappedBar,
                          onPlayBar: _playBar,
                          onSeek: _seek,
                          capo: _capo,
                          onCapo: (c) => setState(() => _capo = c),
                          detectedLabel: _detected?.label ?? '',
                          overrideActive: _keyOverride != null,
                          onKey: _chooseKey,
                          onKeyReset: _keyOverride == null ? null : _chooseKey,
                          pageCtrl: _pageCtrl,
                          page: _page,
                          onPage: (p) => setState(() => _page = p),
                        );
                      },
                    ),
        ),
      ),
    );
  }
}

class _Notebook extends StatelessWidget {
  const _Notebook({
    required this.song,
    required this.position,
    required this.rms,
    required this.kick,
    required this.centroid,
    required this.reveal,
    required this.landing,
    required this.playing,
    required this.fps,
    required this.onToggle,
    required this.onPlayBar,
    required this.tappedBar,
    required this.onSeek,
    required this.capo,
    required this.onCapo,
    required this.detectedLabel,
    required this.overrideActive,
    required this.onKey,
    required this.onKeyReset,
    required this.pageCtrl,
    required this.page,
    required this.onPage,
  });

  final SongAnalysis song;
  final double position;
  final double rms;
  final double kick;
  final double landing;
  final double centroid;
  final double reveal;
  final bool playing;
  final int fps;
  final VoidCallback onToggle;
  final void Function(int barIndex) onPlayBar;
  final int tappedBar;
  final void Function(double seconds) onSeek;
  final int capo;
  final void Function(int capo) onCapo;

  /// The key the analysis named, shown small under the override so the player can always see what
  /// the app heard before they changed it.
  final String detectedLabel;
  final bool overrideActive;
  final VoidCallback onKey;
  final VoidCallback? onKeyReset;
  final PageController pageCtrl;
  final int page;
  final void Function(int page) onPage;

  @override
  Widget build(BuildContext context) {
    final bar = song.barAt(position);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- masthead ----------
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('أوتار',
                      style: const TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 12,
                          letterSpacing: 1.2,
                          color: kInkSoft,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Container(width: 3, height: 3, decoration: const BoxDecoration(color: kInkSoft, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  const Text('دفتر العزف',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AnalyseScreen()),
                    ),
                    child: const Text('حلّل ملف',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInk)),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TunerScreen()),
                    ),
                    child: const Text('الموالف',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                  ),
                  const SizedBox(width: 10),
                  _MicMark(rms: rms, active: playing),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                song.title,
                style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 27,
                  height: 1.1,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 6),
              // bpm · the key this song is being read in · tempo. The key is a control: tap it to
              // say which key or maqam the chords should be read against.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${song.bpm.toStringAsFixed(0)} نبضة',
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                  const Text(' · ',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                  GestureDetector(
                    onTap: onKey,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.key,
                            style: const TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11.5,
                              color: kInk,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: kInkSoft,
                            ),
                          ),
                          const SizedBox(width: 3),
                          const Text('✎',
                              style: TextStyle(fontSize: 10, color: kAccent, height: 1.1)),
                        ],
                      ),
                    ),
                  ),
                  Text(' · ${song.tempoStable ? "إيقاع ثابت" : "إيقاع مش ثابت"}',
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                ],
              ),
              if (overrideActive)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'التحليل قال $detectedLabel — المفتاح ده اختيارك',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 9.5, color: kInkSoft),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: onKeyReset,
                        child: const Text('غيّر',
                            style: TextStyle(fontFamily: 'PlexArabic', fontSize: 9.5, color: kAccent)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              // the rule draws itself, like a line pulled with a ruler
              Align(
                alignment: Alignment.centerRight,
                child: Container(height: 1.2, width: 320 * reveal, color: kRule),
              ),
            ],
          ),
        ),

        // ---------- the living string, in ink ----------
        SizedBox(
          height: 58,
          child: CustomPaint(
            painter: InkStringPainter(rms: rms + kick, centroid: centroid, position: position, reveal: reveal),
          ),
        ),

        // ---------- the sheet: one readable window at a time, never the whole song ----------
        Expanded(
          child: PageView.builder(
            controller: pageCtrl,
            onPageChanged: onPage,
            itemCount: SheetPainter.pageCount(song).clamp(1, 9999),
            itemBuilder: (context, i) {
              return GestureDetector(
                onTapDown: (details) {
                  final box = context.findRenderObject() as RenderBox?;
                  if (box == null) return;
                  final idx = SheetPainter.barIndexAt(details.localPosition, box.size, song, i);
                  if (idx >= 0) onPlayBar(idx);
                },
                behavior: HitTestBehavior.opaque,
                child: CustomPaint(
                  painter: SheetPainter(
                    song: song,
                    tappedBar: tappedBar,
                    page: i,
                    capo: capo,
                    position: position,
                    reveal: reveal,
                    playing: playing,
                    landing: landing,
                    beatPhase: _beatPhase(song, position),
                    isDownbeat: _beatIndex(song, position) % 4 == 0,
                  ),
                  child: const SizedBox.expand(),
                ),
              );
            },
          ),
        ),

        // ---------- footer: legend + transport ----------
        Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: kRule, width: 1)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
          child: Column(
            children: [
              // seek: tap or drag anywhere on the line
              LayoutBuilder(
                builder: (context, constraints) {
                  final frac = song.duration <= 0 ? 0.0 : (position / song.duration).clamp(0.0, 1.0);
                  void seekTo(Offset local) {
                    final f = (local.dx / constraints.maxWidth).clamp(0.0, 1.0);
                    onSeek(f * song.duration);
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seekTo(d.localPosition),
                    onHorizontalDragUpdate: (d) => seekTo(d.localPosition),
                    child: SizedBox(
                      height: 22,
                      child: CustomPaint(painter: _SeekPainter(progress: frac)),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              // capo: the shapes change, the sounding chord does not
              Row(
                children: [
                  Text('كابو',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
                  const SizedBox(width: 8),
                  for (var c = 0; c <= 7; c++)
                    GestureDetector(
                      onTap: () => onCapo(c),
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          border: Border.all(color: capo == c ? kAccent : kRule, width: capo == c ? 1.4 : 1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text('$c',
                            style: TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 10,
                                color: capo == c ? kAccent : kInk)),
                      ),
                    ),
                  const Spacer(),
                  if (capo > 0)
                    Flexible(
                      child: Text(
                        'الشكل ${shapeFor(song.bars.isEmpty ? "C" : song.bars.first.chord, capo)} · بيسمع ${song.bars.isEmpty ? "" : song.bars.first.chord}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _LegendMark(kind: 0, label: 'واثق'),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 1, label: 'متوسط'),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 2, label: 'مش واثق'),
                  const Spacer(),
                  Text('fps $fps',
                      style: const TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  InkWell(
                    onTap: onToggle,
                    child: Icon(playing ? Icons.pause : Icons.play_arrow, size: 30, color: kInk),
                  ),
                  const SizedBox(width: 6),
                  Text(_fmt(position),
                      style: const TextStyle(fontFamily: 'TabMono', fontSize: 12, color: kInk)),
                  const Text(' / ', style: TextStyle(fontFamily: 'TabMono', fontSize: 12, color: kInkSoft)),
                  Text(_fmt(song.duration),
                      style: const TextStyle(fontFamily: 'TabMono', fontSize: 12, color: kInkSoft)),
                  const Spacer(),
                  Text('بار ${bar?.index ?? 0}',
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static int _beatIndex(SongAnalysis song, double position) {
    var i = 0;
    for (var k = 0; k < song.beats.length; k++) {
      if (position >= song.beats[k]) i = k;
    }
    return i;
  }

  static double _beatPhase(SongAnalysis song, double position) {
    final i = _beatIndex(song, position);
    if (i >= song.beats.length) return 0;
    final start = song.beats[i];
    final end = i + 1 < song.beats.length ? song.beats[i + 1] : start + 0.66;
    return ((position - start) / (end - start).clamp(0.05, 2.0)).clamp(0.0, 1.0);
  }

  static String _fmt(double s) {
    final m = s ~/ 60;
    final sec = (s % 60).floor();
    return '$m:${sec.toString().padLeft(2, '0')}';
  }
}

class _MicMark extends StatelessWidget {
  const _MicMark({required this.rms, required this.active});
  final double rms;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: kInk.withValues(alpha: 0.25 + 0.55 * rms), width: 1 + rms * 1.4),
      ),
      child: Icon(Icons.mic_none, size: 13, color: kInk.withValues(alpha: 0.45 + 0.5 * rms)),
    );
  }
}

class _LegendMark extends StatelessWidget {
  const _LegendMark({required this.kind, required this.label});
  final int kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CustomPaint(size: const Size(18, 6), painter: _MarkPainter(kind)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft)),
      ],
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.kind);
  final int kind;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = kInk
      ..strokeWidth = 1.2;
    final y = size.height / 2;
    switch (kind) {
      case 0:
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      case 1:
        for (var x = 0.0; x < size.width; x += 5) {
          canvas.drawLine(Offset(x, y), Offset(x + 2.6, y), p);
        }
      default:
        for (var x = 1.0; x < size.width; x += 5) {
          canvas.drawCircle(Offset(x, y), 1, p..style = PaintingStyle.fill);
        }
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.kind != kind;
}

/// Six strings drawn as ink lines: thickness from the string, amplitude from the real RMS,
/// wobble from the spectral centroid. No glow, no gradient — a pen that moves.
class InkStringPainter extends CustomPainter {
  InkStringPainter({required this.rms, required this.centroid, required this.position, required this.reveal});

  final double rms;
  final double centroid;
  final double position;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 22.0;
    final right = size.width - 22;
    final top = size.height * 0.22;
    final gap = size.height * 0.11;
    for (var i = 0; i < 6; i++) {
      final y = top + i * gap;
      final amplitude = (0.6 + rms * 5.5) * (0.5 + 0.5 * (i / 5));
      final path = Path();
      const segments = 40;
      for (var k = 0; k <= segments; k++) {
        final t = k / segments;
        final x = left + (right - left) * t;
        final env = math.sin(math.pi * t);
        final wobble = math.sin(t * math.pi * 2 * (1.6 + centroid * 2.4) + position * 2.1 + i * 0.7);
        final dy = wobble * amplitude * env * reveal;
        if (k == 0) {
          path.moveTo(x, y + dy);
        } else {
          path.lineTo(x, y + dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7 + (5 - i) * 0.22
          ..color = kInk.withValues(alpha: 0.55 + 0.25 * (i / 5)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant InkStringPainter old) =>
      old.rms != rms || old.centroid != centroid || old.position != position || old.reveal != reveal;
}

/// The sheet: bar numbers, chord symbols in Amiri, a six-line tab staff carrying each chord's
/// voicing, confidence as the chord's underline (solid / dashed / dotted), the playhead in
/// pencil red, and a hand-drawn circle around the chord being played.
class SheetPainter extends CustomPainter {
  SheetPainter({
    required this.song,
    required this.tappedBar,
    required this.page,
    this.capo = 0,
    required this.position,
    required this.reveal,
    required this.playing,
    required this.landing,
    required this.beatPhase,
    required this.isDownbeat,
  });

  final SongAnalysis song;
  final int tappedBar;

  /// Which page of bars this painter draws. A page is [_barsPerPage] bars, which is what fits
  /// readably on a phone; a 157-bar song is 40 pages, not one wall of slivers.
  final int page;
  final int capo;
  final double position;
  final double reveal;
  final bool playing;
  final double landing;
  final double beatPhase;
  final bool isDownbeat;

  static const barsPerPage = 4;

  /// The bars on one page: a window, never the whole song.
  static List<Bar> barsForPage(SongAnalysis song, int page) {
    final start = page * barsPerPage;
    if (start >= song.bars.length) return const [];
    final end = (start + barsPerPage).clamp(0, song.bars.length);
    return song.bars.sublist(start, end);
  }

  static int pageCount(SongAnalysis song) => (song.bars.length / barsPerPage).ceil();

  /// Which bar sits under a tap on this page.
  static int barIndexAt(Offset p, Size size, SongAnalysis song, int page) {
    const left = 22.0;
    final right = size.width - 22;
    if (p.dx < left || p.dx > right) return -1;
    final bars = barsForPage(song, page);
    if (bars.isEmpty) return -1;
    final slotW = (right - left) / bars.length;
    final inPage = ((p.dx - left) / slotW).floor().clamp(0, bars.length - 1);
    return page * barsPerPage + inPage;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // the beat moves the page itself, not one element: fast attack, quick settle,
    // stronger on the downbeat
    if (playing) {
      final lift = math.pow(1 - beatPhase, 3).toDouble() * (isDownbeat ? 3.4 : 1.6);
      canvas.translate(0, -lift);
    }

    final bars = barsForPage(song, page);
    if (bars.isEmpty) return;

    const left = 22.0;
    final right = size.width - 22;
    final usable = right - left;
    const top = 6.0;
    const barNoH = 16.0;
    final inner = size.height - barNoH - 26;
    final chordH = inner * 0.36;
    final staffH = inner * 0.54;
    final slotW = usable / bars.length;

    for (var b = 0; b < bars.length; b++) {
      final bar = bars[b];
      final x0 = left + b * slotW;
      final isCurrent = position >= bar.start && position < bar.end;
      final barReveal = ((reveal - b * 0.06) / 0.4).clamp(0.0, 1.0);

      // bar number
      final no = TextPainter(
        text: TextSpan(
          text: '${bar.index}',
          style: const TextStyle(fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      no.paint(canvas, Offset(x0 + 2, top));

      // the bar's degree in the key the player chose, on the same line as the bar number: the
      // visible proof that the chart is being read against their key, not the analysis' one
      if (bar.degree != null) {
        final deg = TextPainter(
          text: TextSpan(
            text: '${bar.degree}',
            style: TextStyle(
              fontFamily: 'TabMono',
              fontSize: 9,
              color: kAccent.withValues(alpha: 0.35 + 0.65 * barReveal),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        deg.paint(canvas, Offset(x0 + slotW - 6 - deg.width, top));
      }

      // the chords of this bar, each sized to its own stretch: a bar can hold one, two or four
      final parts = bar.parts;
      final land = isCurrent ? (0.92 + 0.08 * landing) : 1.0;
      final barSpan = math.max(0.05, bar.end - bar.start);
      final staffTop = top + barNoH + chordH + 8;
      final stringGap = staffH / 5;

      // staff lines once per bar, the numbers once per chord
      for (var i = 0; i < 6; i++) {
        final y = staffTop + i * stringGap;
        canvas.drawLine(
          Offset(x0 + 2, y),
          Offset(x0 + 2 + (slotW - 10) * barReveal, y),
          Paint()
            ..strokeWidth = 0.8
            ..color = kInk.withValues(alpha: 0.45),
        );
      }

      // one size for every chord in the bar, set by the narrowest of them: a bar of four chords
      // with one huge chord and three cramped ones reads as an accident, not a chart
      double fitSize(String text, double maxWidth) {
        // capped so a bar of one chord and a bar of four do not look like two different charts
        var size = math.min(34.0, (chordH * 0.78).clamp(20.0, 44.0) * land);
        while (size > 12) {
          final tp = TextPainter(
            text: TextSpan(
                text: text,
                style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: size)),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          if (tp.width <= maxWidth - 12) break;
          size -= 1;
        }
        return size;
      }

      var barChordSize = math.min(34.0, (chordH * 0.78).clamp(20.0, 44.0) * land);
      for (final part in parts) {
        final f0 = ((part.start - bar.start) / barSpan).clamp(0.0, 1.0);
        final f1 = ((part.end - bar.start) / barSpan).clamp(0.0, 1.0);
        barChordSize = math.min(
            barChordSize, fitSize(shapeFor(part.chord, capo), math.max(18.0, (f1 - f0) * slotW)));
      }

      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final f0 = ((part.start - bar.start) / barSpan).clamp(0.0, 1.0);
        final f1 = ((part.end - bar.start) / barSpan).clamp(0.0, 1.0);
        final px0 = x0 + f0 * slotW;
        final pw = math.max(18.0, (f1 - f0) * slotW);
        final isCurrentPart = position >= part.start && position < part.end;

        // the chord, at the bar's shared size, so the four of them read as one row
        final displayChord = shapeFor(part.chord, capo);
        final chord = TextPainter(
          text: TextSpan(
            text: displayChord,
            style: TextStyle(
              fontFamily: 'Amiri',
              fontWeight: FontWeight.w700,
              fontSize: barChordSize,
              color: kInk.withValues(alpha: 0.12 + 0.88 * barReveal),
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final cx = px0 + (pw - chord.width) / 2;
        final cy = top + barNoH + (chordH - chord.height) / 2;
        chord.paint(canvas, Offset(cx, cy));

        if (capo > 0) {
          final sounding = TextPainter(
            text: TextSpan(
              text: part.chord,
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft.withValues(alpha: 0.85)),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          sounding.paint(canvas, Offset(cx + (chord.width - sounding.width) / 2, cy + chord.height - 2));
        }

        // confidence underline under the chord, in ink
        final markY = top + barNoH + chordH - 6;
        final markW = math.min(chord.width, pw - 10);
        final markX = cx + (chord.width - markW) / 2;
        final hasRoom = pw >= 34;
        final band = part.confidence >= 0.62
            ? ConfidenceBand.sure
            : part.confidence >= 0.42
                ? ConfidenceBand.unsure
                : ConfidenceBand.guessing;
        if (hasRoom) {
          _confidenceMark(canvas, Offset(markX, markY), markW, band, barReveal);
        }

        // hand-drawn circle around the chord being played, or the one just tapped
        final isTapped = bar.index - 1 == tappedBar;
        if ((isCurrentPart && playing) || (isTapped && pi == 0)) {
          _pencilCircle(canvas, Rect.fromLTWH(cx - 6, cy - 4, chord.width + 12, chord.height + 6));
        }

        // The neck sketch is one column per bar, not one per chord: four columns of numbers in a
        // bar's width was unreadable at 390, measured on a still. The column shows the chord under
        // the playhead while playing, and the bar's first chord otherwise.
        final activePart = parts.firstWhere(
          (p) => position >= p.start && position < p.end,
          orElse: () => parts.first,
        );
        if (!identical(activePart, part)) {
          // nothing to draw here: the numbers belong to the bar's column, not to each chord
        } else {
        final shape = voicingFor(part.chord);
        final colX = x0 + slotW / 2;
        final played = <int>[for (var i = 0; i < 6; i++) if (shape[i] != null) i];
        var litIndex = -1;
        var litFade = 0.0;
        if (isCurrentPart && playing && played.isNotEmpty) {
          final partLen = math.max(0.05, part.end - part.start);
          final phase = ((position - part.start) / (partLen / 2)).clamp(0.0, 1.999);
          final strum = (phase * played.length).floor() % played.length;
          litIndex = played[strum];
          litFade = 1 - ((phase * played.length) % 1.0);
        }
        for (var i = 0; i < 6; i++) {
          final fret = shape[i];
          if (fret == null) continue;
          final y = staffTop + i * stringGap;
          final lit = i == litIndex;
          final tp = TextPainter(
            text: TextSpan(
              text: '$fret',
              style: TextStyle(
                fontFamily: 'TabMono',
                fontSize: math.min(11.0, stringGap * 1.35),
                color: lit ? kAccent : kInk.withValues(alpha: 0.25 + 0.75 * barReveal),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          if (lit) {
            canvas.drawCircle(
              Offset(colX, y),
              math.min(stringGap * 0.95, 9) * (0.85 + 0.15 * litFade),
              Paint()..color = kAccent.withValues(alpha: 0.10 + 0.12 * litFade),
            );
          }
          canvas.drawRect(
            Rect.fromCenter(center: Offset(colX, y), width: tp.width + 3, height: tp.height * 0.9),
            Paint()..color = kPaper,
          );
          tp.paint(canvas, Offset(colX - tp.width / 2, y - tp.height / 2));
          if (lit) {
            canvas.drawLine(
              Offset(colX - 16, y),
              Offset(colX + 16, y),
              Paint()
                ..strokeWidth = 1.6
                ..color = kAccent.withValues(alpha: 0.35 * litFade),
            );
          }
        }

        }

        // a hairline between two chords of the same bar, so the split is visible even in ink
        if (pi > 0) {
          canvas.drawLine(
            Offset(px0, top + barNoH),
            Offset(px0, staffTop + staffH + 5),
            Paint()
              ..strokeWidth = 0.6
              ..color = kInk.withValues(alpha: 0.18),
          );
        }
      }

      // barline
      canvas.drawLine(
        Offset(x0 + slotW - 1, top + barNoH),
        Offset(x0 + slotW - 1, staffTop + staffH + 5),
        Paint()
          ..strokeWidth = 0.9
          ..color = kInk.withValues(alpha: 0.35),
      );
    }

    // beat marks under the staff, for the beats that fall on this page
    final staffTop = top + barNoH + chordH + 8;
    final stampReveal = ((reveal - 0.45) / 0.3).clamp(0.0, 1.0);
    if (stampReveal > 0) {
      for (var i = 0; i < song.beats.length; i++) {
        final t = song.beats[i];
        final idx = song.bars.indexWhere((b) => t >= b.start && t < b.end);
        if (idx < 0 || idx ~/ barsPerPage != page) continue;
        final local = ((stampReveal * song.beats.length) - i).clamp(0.0, 1.0);
        if (local <= 0) continue;
        final inPage = idx - page * barsPerPage;
        final bar = song.bars[idx];
        final bx = left + inPage * slotW + ((t - bar.start) / (bar.end - bar.start)) * slotW;
        final h = 6 * Curves.easeOutBack.transform(local);
        canvas.drawLine(
          Offset(bx, staffTop + staffH + 2),
          Offset(bx, staffTop + staffH + 2 + h),
          Paint()
            ..strokeWidth = (i % 4 == 0) ? 1.4 : 0.9
            ..color = kInk.withValues(alpha: 0.5 * local),
        );
      }
    }

    // system rule
    canvas.drawLine(
      Offset(left, staffTop + staffH + 5),
      Offset(left + usable, staffTop + staffH + 5),
      Paint()
        ..strokeWidth = 1.1
        ..color = kInk.withValues(alpha: 0.5),
    );

    // playhead: a pencil line down the current bar, when it is on this page
    final currentIdx = song.bars.indexWhere((b) => position >= b.start && position < b.end);
    if (currentIdx >= 0 && currentIdx ~/ barsPerPage == page) {
      final inPage = currentIdx - page * barsPerPage;
      final bar = song.bars[currentIdx];
      final frac = ((position - bar.start) / (bar.end - bar.start)).clamp(0.0, 1.0);
      final x = left + inPage * slotW + frac * slotW;
      canvas.drawLine(
        Offset(x, top + 2),
        Offset(x, staffTop + staffH + 5),
        Paint()
          ..strokeWidth = 1.4
          ..color = kAccent.withValues(alpha: 0.85),
      );
    }
  }

  void _confidenceMark(Canvas canvas, Offset at, double width, ConfidenceBand band, double reveal) {
    final p = Paint()
      ..color = kInk.withValues(alpha: 0.55 * reveal)
      ..strokeWidth = 1.2;
    switch (band) {
      case ConfidenceBand.sure:
        canvas.drawLine(at, Offset(at.dx + width, at.dy), p);
      case ConfidenceBand.unsure:
        for (var x = 0.0; x < width; x += 5) {
          canvas.drawLine(Offset(at.dx + x, at.dy), Offset(at.dx + math.min(x + 2.8, width), at.dy), p);
        }
      case ConfidenceBand.guessing:
        for (var x = 1.0; x < width; x += 5) {
          canvas.drawCircle(Offset(at.dx + x, at.dy), 1.0, Paint()..color = kInk.withValues(alpha: 0.55 * reveal));
        }
    }
  }

  void _pencilCircle(Canvas canvas, Rect r) {
    final path = Path();
    const steps = 36;
    final cx = r.center.dx;
    final cy = r.center.dy;
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * math.pi * 2;
      final wobble = 1 + 0.045 * math.sin(a * 3 + 1.2) + 0.02 * math.sin(a * 7);
      final x = cx + math.cos(a) * (r.width / 2 + 3) * wobble;
      final y = cy + math.sin(a) * (r.height / 2 + 3) * wobble;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = kAccent.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant SheetPainter old) =>
      old.song != song ||
      old.position != position ||
      old.reveal != reveal ||
      old.playing != playing ||
      old.tappedBar != tappedBar ||
      old.capo != capo;
}


/// The seek line: a ruled pencil line with the played part in ink and a small mark at the playhead.
class _SeekPainter extends CustomPainter {
  _SeekPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 1.2
        ..color = kRule,
    );
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * progress, y),
      Paint()
        ..strokeWidth = 1.6
        ..color = kInk.withValues(alpha: 0.75),
    );
    final x = size.width * progress;
    canvas.drawCircle(Offset(x, y), 3.2, Paint()..color = kAccent);
  }

  @override
  bool shouldRepaint(covariant _SeekPainter old) => old.progress != progress;
}
