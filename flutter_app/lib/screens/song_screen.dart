import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../audio/chord_synth.dart';
import '../l10n/strings.dart';
import '../models/chord_corrections.dart';
import '../models/envelope.dart';
import '../models/melody_tab.dart';
import '../models/song_analysis.dart';
import '../storage/chord_correction_store.dart';
import '../storage/song_key_store.dart';
import '../tab/capo.dart';
import '../theory/keys.dart';
import '../theory/regrid.dart';
import '../theory/scales.dart' show scales;
import '../widgets/fretboard.dart';
import 'analyse_screen.dart';
import 'band_screen.dart';
import 'key_sheet.dart';
import 'tuner_screen.dart';

// The musician's notebook: warm paper, ink, one pencil accent.
// The palette lives in lib/theme/palette.dart and follows the mode; it is re-exported here because
// every screen already imports its colours from this file.
import '../theme/palette.dart';

export '../theme/palette.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

class SongScreen extends StatefulWidget {
  const SongScreen({
    super.key,
    this.revealOnStart = true,
    this.initialSong,
    this.initialEnvelope,
    this.audioPath,
    this.openKeySheetOnStart = false,
    this.openPracticeOnStart = false,
    this.openChordPickerOnStart = false,
    this.initialKey,
    this.initialTab,
    this.initialTabOffered = false,
    this.initialBeatsPerBar = 4,
    this.initialDownbeat = 0,
    this.gridConfidenceOverride,
  });

  final bool revealOnStart;

  /// The grid to open with. Only the deterministic screenshot start (AWTAR_START=grid) sets it;
  /// a player changes the grid from the sheet's own header.
  final int initialBeatsPerBar;
  final int initialDownbeat;

  /// Only the deterministic screenshot start (AWTAR_START=gridwarning) sets this, to show the sheet
  /// when the analysis is unsure of the grid. A player sees the value the analysis computed.
  final double? gridConfidenceOverride;

  /// An analysed file, when the screen is opened from the analyser. Null means the demo asset.
  final SongAnalysis? initialSong;
  final Envelope? initialEnvelope;

  /// Path to the audio file on the device. Null means the bundled demo clip.
  final String? audioPath;

  /// Open the key sheet as soon as the song is loaded. Used by the deterministic screenshot start
  /// (AWTAR_START=key), never by a player.
  final bool openKeySheetOnStart;

  /// Start with practice on, the loop set and the recording slower. Only the screenshot start
  /// (AWTAR_START=songpractice) sets it.
  final bool openPracticeOnStart;

  /// Correct one chord and open the picker on it, for the screenshot start only.
  final bool openChordPickerOnStart;

  /// A key to read the song in from the first frame. Only the screenshot start (AWTAR_KEY) sets it.
  final KeyOverride? initialKey;

  /// Tab read from the audio, when the material is single-line. Null means no panel: a strummed
  /// song has no line to read, and the panel must not pretend it does.
  final MelodyTab? initialTab;

  /// True when a tab was attempted on this audio and not offered, so the sheet can say why in one
  /// line instead of leaving a silence where the panel would be.
  final bool initialTabOffered;

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> with TickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _chordPlayer = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<void>? _doneSub;
  late final Ticker _ticker;
  late final AnimationController _reveal;
  late final AnimationController _landing;

  SongAnalysis? _song;

  /// The player's own grid. 4 beats to the bar is the analysis as found; 8 and 2 are the halved
  /// and doubled readings a musician reaches for when the detector picks the wrong octave, and
  /// firstDownbeat is how many beats to skip before the first bar line (a pickup).
  int _beatsPerBar = 4;
  int _firstDownbeat = 0;
  MelodyTab? _tab;
  Envelope? _env;
  Object? _error;

  double _position = 0;
  double _smoothRms = 0;
  double _smoothCentroid = 0;
  double _kick = 0;
  int _tappedBar = -1;
  String _lastChord = '';
  int _fps = 0;
  int _framesThisSecond = 0;
  double _fpsWindowStart = 0;
  double _lastTick = 0;
  bool _playing = false;

  // Cached regrid output so 60–120 fps playback ticks never rebuild bar objects on every frame.
  SongAnalysis? _regridSource;
  int _regridBeats = 4;
  int _regridDownbeat = 0;
  SongAnalysis? _regridCached;

  // ---------- practice: a loop over a bar range, and the same music slower ----------
  bool _practice = false;

  // ---------- the player's own chord corrections ----------
  /// The chart as the analysis gave it. Corrections are applied on top of this, never to a copy of
  /// a copy, so undoing one really puts the analysis back.
  SongAnalysis? _rawSong;
  ChordCorrections _corrections = ChordCorrections.empty;
  String? _correctionId;
  int _loopFrom = 0;
  int _loopTo = 3;

  /// 1.0 is the recording's own tempo. Slower is the point of the loop, and the player keeps the
  /// pitch where it is, so the notes he is learning do not move under his hand.
  double _speed = 1.0;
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

  void _syncTicker(bool shouldRun) {
    if (shouldRun) {
      if (!_ticker.isActive) {
        _lastTick = 0;
        _ticker.start();
      }
    } else {
      if (_ticker.isActive) {
        _ticker.stop();
      }
      _lastTick = 0;
    }
  }

  @override
  void initState() {
    _beatsPerBar = widget.initialBeatsPerBar;
    _firstDownbeat = widget.initialDownbeat;
    super.initState();
    _reveal = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2200));
    _landing = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260));
    // Do NOT start the 60/120 Hz ticker while paused — start it only when playback begins.
    _ticker = createTicker(_onTick);

    _posSub = _player.onPositionChanged.listen((d) {
      final pos = d.inMicroseconds / 1e6;
      final loop = _loopSeconds;
      if (_practice && _playing && loop != null && pos >= loop.$2 - 0.02) {
        _player.seek(Duration(milliseconds: (loop.$1 * 1000).round()));
        _position = loop.$1;
        return;
      }
      _position = pos;
    });
    _doneSub = _player.onPlayerComplete.listen((_) {
      _syncTicker(false);
      if (mounted) {
        setState(() {
          _playing = false;
          _started = false;
        });
      }
    });
    _load();
  }

  Future<void> _load() async {
    if (widget.initialSong != null && widget.initialEnvelope != null) {
      setState(() {
        _rawSong = widget.initialSong;
        _song = widget.initialSong;
        _env = widget.initialEnvelope;
        _tab = widget.initialTab;
      });
      await _safeRestore();
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
      await _runStartHooks();
      return;
    }
    try {
      final results = await Future.wait([
        SongAnalysis.loadAsset('assets/demo/analysis.json'),
        Envelope.loadAsset('assets/demo/envelope.json'),
      ]);
      if (!mounted) return;
      setState(() {
        _rawSong = results[0] as SongAnalysis;
        _song = results[0] as SongAnalysis;
        _env = results[1] as Envelope;
      });
      await _safeRestore();
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
      await _runStartHooks();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  // ---------------------------------------------------------------- key / maqam override

  List<Mode> get _allModes => [
        for (final s in scales) Mode.fromScale(s),
        for (final m in _maqamat ?? const <Map<String, dynamic>>[])
          Mode.fromMaqam(m),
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

  /// A stored correction that cannot be read is not a reason to lose the chart: the song opens
  /// with the analysis' own chords and the player can correct them again.
  Future<void> _safeRestore() async {
    try {
      await _restoreCorrections();
    } catch (_) {
      // keep the analysis as it came
    }
  }

  /// The screenshot starts: practice on, the loop set, and for one of them a corrected chord with
  /// the picker open on it. Never reached by a player.
  Future<void> _runStartHooks() async {
    if (!widget.openPracticeOnStart) return;
    // a screenshot hook is a convenience: it must never be the reason the sheet fails to open
    try {
      await _setPractice(true);
      // the correction and the picker come first: on the web build the audio call can stop the
      // rest of this hook, and the still has to show the picker
      if (widget.openChordPickerOnStart && mounted) {
        await _correctChord(1, 0, 'G7');
        if (mounted) await _showChordPicker(1, 0);
      }
      await _setSpeed(0.75);
    } catch (_) {
      // keep the screen
    }
  }

  SongAnalysis? _computeDisplay(
    SongAnalysis? raw,
    ChordCorrections corrections,
    KeyOverride? override,
  ) {
    if (raw == null || override == null) return null;
    final mode = _modeById(override.modeId);
    if (mode == null) return null;
    final overridden =
        _applyKeyTo(raw, mode, override.root, correct: override.correct);
    return corrections.apply(overridden);
  }

  /// Bring back the chords the player corrected for this file, before anything draws the chart.
  Future<void> _restoreCorrections() async {
    final raw = _rawSong;
    if (raw == null) return;
    final id = ChordCorrectionStore.keyFor(
      audioPath: widget.audioPath,
      title: raw.title,
      duration: raw.duration,
    );
    final corrections = await ChordCorrectionStore.load(id);
    if (!mounted) return;
    setState(() {
      _correctionId = id;
      _corrections = corrections;
      _song = corrections.apply(raw);
      _display = _computeDisplay(raw, corrections, _keyOverride);
    });
  }

  /// One chord changed by hand, or put back to what the analysis said when [chord] is null.
  Future<void> _correctChord(int bar, int part, String? chord) async {
    final raw = _rawSong;
    if (raw == null || bar < 0 || bar >= raw.bars.length) return;
    // the bar's own number is what the sheet and the storage both key on
    final number = raw.bars[bar].index;
    final next = _corrections.withChord(number, part, chord);
    setState(() {
      _corrections = next;
      _song = next.apply(raw);
      _display = _computeDisplay(raw, next, _keyOverride);
    });
    final id = _correctionId;
    if (id != null) await ChordCorrectionStore.save(id, next);
  }

  static const List<String> _customRoots = [
    'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B',
  ];
  static const List<String> _customQualities = [
    '', 'm', '7', 'maj7', 'm7', 'dim', 'aug', 'sus2', 'sus4',
  ];

  /// The picker: the analysis' own chord, the key's own chords, a full custom root+quality builder,
  /// and the way back.
  Future<void> _showChordPicker(int barIndex, int partIndex) async {
    final visibleSong = _display ?? _song;
    if (visibleSong == null || barIndex < 0 || barIndex >= visibleSong.bars.length) return;
    final bar = visibleSong.bars[barIndex];
    final parts = bar.parts;
    if (partIndex < 0 || partIndex >= parts.length) return;
    final current = parts[partIndex].chord;
    final analysed = (_rawSong != null && barIndex < _rawSong!.bars.length)
        ? _rawSong!.bars[barIndex].parts.elementAtOrNull(partIndex)?.chord ?? current
        : current;
    final choices = [
      if (current != analysed) current,
      ...chordChoices(current: analysed, key: visibleSong.key),
    ];
    final corrected = _corrections.isCorrected(bar.index, partIndex);

    var customRoot = 'C';
    var customQual = '';
    for (final r in _customRoots.reversed) {
      if (current.startsWith(r)) {
        customRoot = r;
        final rest = current.substring(r.length).split('/').first;
        if (_customQualities.contains(rest)) customQual = rest;
        break;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kPaper,
      shape: const RoundedRectangleBorder(),
      builder: (sheetContext) {
        final s = L10n.of(sheetContext);
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final customChord = '$customRoot$customQual';
            return Directionality(
              textDirection: L10n.directionOf(sheetContext),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.sheetBarChord(bar.index),
                        style: TextStyle(
                            fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 20, color: kInk)),
                    const SizedBox(height: 2),
                    Text(s.sheetAnalysisSaid(analysed),
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final choice in choices)
                          GestureDetector(
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _correctChord(barIndex, partIndex,
                                  choice == analysed && !corrected ? null : choice);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: choice == current ? kAccent : kRule,
                                    width: choice == current ? 1.4 : 1),
                              ),
                              child: Text(choice,
                                  style: TextStyle(
                                      fontFamily: 'Amiri',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 18,
                                      color: choice == current ? kAccent : kInk)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(s.sheetCustomChord,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final r in _customRoots)
                            GestureDetector(
                              onTap: () => setSheetState(() => customRoot = r),
                              child: Container(
                                margin: const EdgeInsetsDirectional.only(end: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: customRoot == r ? kAccent : kRule,
                                    width: customRoot == r ? 1.4 : 1,
                                  ),
                                ),
                                child: Text(
                                  r,
                                  style: TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 11,
                                    color: customRoot == r ? kAccent : kInk,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final q in _customQualities)
                                  GestureDetector(
                                    onTap: () => setSheetState(() => customQual = q),
                                    child: Container(
                                      margin: const EdgeInsetsDirectional.only(end: 5),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: customQual == q ? kAccent : kRule,
                                          width: customQual == q ? 1.4 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        q.isEmpty ? 'maj' : q,
                                        style: TextStyle(
                                          fontFamily: 'TabMono',
                                          fontSize: 10.5,
                                          color: customQual == q ? kAccent : kInk,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _correctChord(barIndex, partIndex, customChord);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: kInk,
                              border: Border.all(color: kInk),
                            ),
                            child: Text(
                              '${s.sheetApplyChord} $customChord',
                              style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 11,
                                color: kPaper,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (corrected) ...[
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _correctChord(barIndex, partIndex, null);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(border: Border.all(color: kRule)),
                          child: Text(s.sheetBackToAnalysis,
                              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInk)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Bring back the key this song was last read in, if the player set one.
  Future<void> _restoreKey() async {
    final song = _song;
    final raw = _rawSong;
    if (song == null || raw == null) return;
    final detected = DetectedKey.parse(raw.key);
    await _loadMaqamData();
    final stored = widget.initialKey ?? await SongKeyStore.load(raw);
    final mode = stored == null ? null : _modeById(stored.modeId);
    if (!mounted) return;
    setState(() {
      _detected = detected;
      if (stored != null && mode != null) {
        _keyOverride = stored;
        _display = _computeDisplay(raw, _corrections, stored);
      }
    });
    if (widget.openKeySheetOnStart) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted) await _chooseKey();
    }
  }

  /// The same song, renamed through the chosen mode (see [applyKeyToSong]).
  SongAnalysis _applyKeyTo(SongAnalysis song, Mode mode, int root,
          {bool correct = false}) =>
      applyKeyToSong(song, mode, root, correct: correct);

  Future<void> _chooseKey() async {
    final song = _song;
    final raw = _rawSong ?? song;
    final detected =
        _detected ?? (raw == null ? null : DetectedKey.parse(raw.key));
    if (song == null || raw == null || detected == null) return;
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
      await SongKeyStore.save(raw, null);
      return;
    }
    final mode = _modeById(chosen.modeId);
    if (mode == null) return;
    setState(() {
      _keyOverride = chosen;
      _display = _computeDisplay(raw, _corrections, chosen);
    });
    await SongKeyStore.save(raw, chosen);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _doneSub?.cancel();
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
      _syncTicker(false);
      if (mounted) setState(() => _playing = false);
      return;
    }
    final path = widget.audioPath;
    final source =
        path == null ? AssetSource('demo/demo.m4a') : DeviceFileSource(path);
    if (!_started) {
      await _player.play(source,
          position: Duration(milliseconds: (_position * 1000).round()));
      _started = true;
    } else {
      await _player.resume();
    }
    try {
      await _player.setPlaybackRate(_speed);
    } catch (_) {
      // a player that refuses a rate must not break the screen
    }
    _syncTicker(true);
    if (mounted) setState(() => _playing = true);
  }

  Future<void> _seek(double seconds) async {
    final song = _song;
    if (song == null) return;
    final target = seconds.clamp(0.0, song.duration);
    if (_started) {
      try {
        await _player
            .seek(Duration(milliseconds: (target * 1000).round()))
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    if (mounted) setState(() => _position = target);
  }

  /// The loop as seconds, or null when the song has no bars or practice is off.
  (double, double)? get _loopSeconds {
    final song = _song;
    if (song == null || song.bars.isEmpty) return null;
    final from = _loopFrom.clamp(0, song.bars.length - 1);
    final to = _loopTo.clamp(from, song.bars.length - 1);
    return (song.bars[from].start, song.bars[to].end);
  }

  Future<void> _setSpeed(double speed) async {
    setState(() => _speed = speed);
    try {
      await _player.setPlaybackRate(speed);
    } catch (_) {}
  }

  Future<void> _setPractice(bool on) async {
    setState(() {
      _practice = on;
      if (on) {
        final song = _song;
        if (song != null && song.bars.isNotEmpty) {
          final bar = song.barAt(_position);
          _loopFrom = ((bar?.index ?? 1) - 1).clamp(0, song.bars.length - 1);
          _loopTo = (_loopFrom + 3).clamp(_loopFrom, song.bars.length - 1);
        }
      }
    });
    final loop = _loopSeconds;
    if (on && loop != null) await _seek(loop.$1);
  }

  Future<void> _playBar(int index) async {
    final song = _display ?? _song;
    if (song == null || index < 0 || index >= song.bars.length) return;
    final bar = song.bars[index];
    setState(() {
      _tappedBar = index;
    });
    try {
      await _chordPlayer.stop();
      await _chordPlayer.play(BytesSource(ChordSynth.strum(bar.chord)),
          volume: 0.9);
    } catch (_) {}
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
      pos += dt * _speed;
      final dur = _song?.duration ?? 0;
      if (dur > 0 && pos >= dur) {
        pos = dur;
        _playing = false;
        _syncTicker(false);
      }
    }
    final env = _env;
    if (env != null) {
      final target = env.rmsAt(pos);
      _smoothRms += (target - _smoothRms) * math.min(1, dt * 18);
      _smoothCentroid +=
          (env.centroidAt(pos) - _smoothCentroid) * math.min(1, dt * 6);
      final attack = math.max(0.0, target - _smoothRms);
      _kick = math.max(_kick * (1 - dt * 6), attack * 3.2);
    }
    final activeSong = _display ?? _song;
    final chordNow = activeSong?.barAt(pos)?.chord ?? '';
    if (chordNow.isNotEmpty && chordNow != _lastChord) {
      _lastChord = chordNow;
      _landing.forward(from: 0);
    }
    if (activeSong != null && _playing && activeSong.bars.isNotEmpty) {
      final idx = activeSong.bars.indexWhere((b) => pos >= b.start && pos < b.end);
      if (idx >= 0) {
        final target = idx ~/ SheetPainter.barsPerPageFor(activeSong);
        if (target != _page) {
          _page = target;
          if (_pageCtrl.hasClients) {
            _pageCtrl.animateToPage(target,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic);
          }
        }
      }
    }
    if (mounted) setState(() => _position = pos);
  }

  SongAnalysis? _resolveSong() {
    final base = _display ?? _song;
    if (base == null) return null;
    if (_beatsPerBar == 4 && _firstDownbeat == 0) return base;
    if (identical(_regridSource, base) &&
        _regridBeats == _beatsPerBar &&
        _regridDownbeat == _firstDownbeat &&
        _regridCached != null) {
      return _regridCached;
    }
    final computed = regrid(
      base,
      beatsPerBar: _beatsPerBar,
      firstDownbeat: _firstDownbeat,
    );
    _regridSource = base;
    _regridBeats = _beatsPerBar;
    _regridDownbeat = _firstDownbeat;
    _regridCached = computed;
    return computed;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final song = _resolveSong();
    final env = _env;

    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: L10n.directionOf(context),
          child: _error != null
              ? Center(
                  child: Text(s.sheetLoadFailed('$_error'),
                      style: TextStyle(color: kInkSoft)))
              : song == null || env == null
                  ? Center(child: CircularProgressIndicator(color: kInk))
                  : AnimatedBuilder(
                      animation: Listenable.merge([_reveal, _landing]),
                      builder: (context, _) {
                        final reveal = reduceMotion
                            ? 1.0
                            : Curves.easeOutCubic.transform(_reveal.value);
                        return _Notebook(
                          song: song,
                          tab: _tab,
                          tabOffered: widget.initialTabOffered,
                          position: _position,
                          practice: _practice,
                          loopFrom: _loopFrom,
                          loopTo: _loopTo,
                          speed: _speed,
                          onPractice: _setPractice,
                          onLoop: (from, to) => setState(() {
                            _loopFrom = from;
                            _loopTo = to;
                          }),
                          onSpeed: _setSpeed,
                          corrected: _corrections.byBar.keys.toSet(),
                          onChordTap: _showChordPicker,
                          rms: _smoothRms,
                          kick: _kick,
                          centroid: _smoothCentroid,
                          reveal: reveal,
                          landing: reduceMotion
                              ? 1.0
                              : Curves.easeOutBack.transform(_landing.value),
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
                          gridLabel: s.sheetBars(_beatsPerBar),
                          gridUnsure: (widget.gridConfidenceOverride ??
                                  song.tempoConfidence) <
                              0.45,
                          onTempo: () => setState(() {
                            // tap to change the reading: four to the bar, then twice as long, then
                            // half as long, then back. Tapping, because a guitarist counts by ear.
                            _beatsPerBar = _beatsPerBar == 4
                                ? 8
                                : _beatsPerBar == 8
                                    ? 2
                                    : 4;
                          }),
                          onDownbeat: (d) => setState(() {
                            final next = _firstDownbeat + d;
                            _firstDownbeat = next < 0 ? 0 : (next > 3 ? 3 : next);
                          }),
                          pageCtrl: _pageCtrl,
                          page: _page,
                          onPage: (p) => setState(() => _page = p),
                          onOpenBand: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => BandScreen(
                                  song: song,
                                  envelope: env,
                                  melody: _tab == null
                                      ? const []
                                      : [
                                          for (final n in _tab!.notes)
                                            (start: n.start, midi: n.midi),
                                        ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
        ),
      ),
    );
  }
}

/// A bar number with a step either side: the loop is a range, and both ends move.
class _LoopStep extends StatelessWidget {
  const _LoopStep({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final int value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    Widget step(String sign, VoidCallback? onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 22,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                border: Border.all(
                    color: onTap == null ? kRule.withValues(alpha: 0.4) : kRule)),
            child: Text(sign,
                style: TextStyle(
                    fontFamily: 'TabMono',
                    fontSize: 11,
                    color: onTap == null ? kInkSoft.withValues(alpha: 0.4) : kInk)),
          ),
        );

    return Row(
      children: [
        Text(label,
            style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
        const SizedBox(width: 6),
        step('−', onMinus),
        Container(
          width: 30,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: kRule)),
          child: Text('$value',
              style: TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kInk)),
        ),
        step('+', onPlus),
      ],
    );
  }
}

class _Notebook extends StatelessWidget {
  const _Notebook({
    required this.song,
    this.tab,
    this.tabOffered = false,
    required this.position,
    required this.rms,
    required this.kick,
    required this.centroid,
    required this.reveal,
    required this.landing,
    required this.playing,
    required this.fps,
    required this.practice,
    required this.loopFrom,
    required this.loopTo,
    required this.speed,
    required this.onPractice,
    required this.onLoop,
    required this.onSpeed,
    required this.corrected,
    required this.onChordTap,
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
    required this.gridLabel,
    required this.gridUnsure,
    required this.onTempo,
    required this.onDownbeat,
    required this.pageCtrl,
    required this.page,
    required this.onPage,
    required this.onOpenBand,
  });

  final SongAnalysis song;

  /// Tab read from the audio, when there is one. Null on a strummed song.
  final MelodyTab? tab;

  /// True when a tab was attempted and not offered: the sheet says why in one line.
  final bool tabOffered;
  final double position;
  final double rms;
  final double kick;
  final double landing;
  final double centroid;
  final double reveal;
  final bool playing;
  final int fps;

  /// Practice: a loop over two bars and the recording slowed without moving the pitch.
  final bool practice;
  final int loopFrom;
  final int loopTo;
  final double speed;
  final void Function(bool on) onPractice;
  final void Function(int from, int to) onLoop;
  final void Function(double speed) onSpeed;

  /// The chords the player changed by hand, as 'bar:part'.
  final Set<String> corrected;
  final void Function(int bar, int part) onChordTap;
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

  /// The grid control: the reading the sheet is counting in, a tap to change it, and a step for the
  /// first downbeat. On the sheet's own header, because the sheet is where the player sees it wrong.
  final String gridLabel;

  /// True when the analysis is not sure of the beat grid, so the sheet says so instead of printing
  /// a wrong grid quietly.
  final bool gridUnsure;
  final VoidCallback onTempo;
  final ValueChanged<int> onDownbeat;
  final PageController pageCtrl;
  final int page;
  final void Function(int page) onPage;
  final VoidCallback onOpenBand;

  /// The chord the playhead is on, as the shape to play (capo applied).
  String _chordUnderPlayhead() {
    for (final b in song.bars) {
      if (position >= b.start && position < b.end) {
        for (final p in b.parts) {
          if (position >= p.start && position < p.end) {
            return shapeFor(p.chord, capo);
          }
        }
        return shapeFor(b.chord, capo);
      }
    }
    return song.bars.isEmpty ? 'C' : shapeFor(song.bars.first.chord, capo);
  }

  /// The same chord as it sounds, which is what the capo line names.
  String _soundingUnderPlayhead() {
    for (final b in song.bars) {
      if (position >= b.start && position < b.end) {
        for (final p in b.parts) {
          if (position >= p.start && position < p.end) return p.chord;
        }
        return b.chord;
      }
    }
    return song.bars.isEmpty ? 'C' : song.bars.first.chord;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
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
                  Text(s.appName,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 12,
                          letterSpacing: 1.2,
                          color: kInkSoft,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                          color: kInkSoft, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Text(s.appTagline,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 12,
                          color: kInkSoft)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AnalyseScreen()),
                    ),
                    child: Text(s.sheetAnalyseFile,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInk)),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TunerScreen()),
                    ),
                    child: Text(s.tunerTitle,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInkSoft)),
                  ),
                  const SizedBox(width: 10),
                  _MicMark(rms: rms, active: playing),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                song.title,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 27,
                  height: 1.1,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 6),
              // bpm · the key this song is being read in · tempo · band parts.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: onTempo,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                          s.sheetBpm(song.bpm.toStringAsFixed(0), gridLabel),
                          style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInk,
                            decoration: TextDecoration.underline,
                            decorationStyle: TextDecorationStyle.dotted,
                            decorationColor: kInkSoft,
                          )),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onDownbeat(-1),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      child: Text('◀',
                          style: TextStyle(fontSize: 9, color: kInkSoft, height: 1.2)),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onDownbeat(1),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      child: Text('▶',
                          style: TextStyle(fontSize: 9, color: kInkSoft, height: 1.2)),
                    ),
                  ),
                  Text(' · ',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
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
                            style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11.5,
                              color: kInk,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: kInkSoft,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Text('✎',
                              style: TextStyle(
                                  fontSize: 10, color: kAccent, height: 1.1)),
                        ],
                      ),
                    ),
                  ),
                  Text(
                      ' · ${song.tempoStable ? s.sheetTempoSteady : s.sheetTempoUnsteady}',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                  Text(' · ',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                  GestureDetector(
                    onTap: onOpenBand,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        s.sheetBand,
                        style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kAccent,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                          decorationColor: kAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (gridUnsure)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Text('✳',
                          style: TextStyle(fontSize: 9, color: kAccent, height: 1.2)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          s.sheetGridUnclear,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic', fontSize: 9.5, color: kAccent),
                        ),
                      ),
                    ],
                  ),
                ),
              if (overrideActive)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.sheetKeyOverride(detectedLabel),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 9.5,
                              color: kInkSoft),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: onKeyReset,
                        child: Text(s.sheetChange,
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 9.5,
                                color: kAccent)),
                      ),
                    ],
                  ),
                ),
              // what the marks beside the chords mean, said once, only when a key was chosen
              if (overrideActive)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(s.sheetDegreeLegend,
                      style: TextStyle(
                          fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft)),
                ),
              const SizedBox(height: 12),
              // the rule draws itself, like a line pulled with a ruler
              Align(
                alignment: Alignment.centerRight,
                child:
                    Container(height: 1.2, width: 320 * reveal, color: kRule),
              ),
            ],
          ),
        ),

        // ---------- a tab was read and not offered: say why, in one line ----------
        if (tab == null && tabOffered)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
            child: Text(
              s.sheetNoTabLine,
              style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 10.5,
                  color: kInk.withValues(alpha: 0.62)),
            ),
          ),

        // ---------- what this tab is, said on the tab itself ----------
        if (tab != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
            child: Row(
              children: [
                Text(s.sheetSingleLineTab,
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 11,
                        color: kInk.withValues(alpha: 0.85))),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tabCaveat(tab!, s),
                    textAlign: TextAlign.left,
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 10.5,
                        color: kInk.withValues(alpha: 0.62)),
                  ),
                ),
              ],
            ),
          ),

        // ---------- the sheet: one readable window at a time, never the whole song ----------
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final pageSize = Size(box.maxWidth, box.maxHeight);
            return PageView.builder(
              controller: pageCtrl,
              onPageChanged: onPage,
              itemCount: SheetPainter.pageCount(song, pageSize, withTab: tab != null),
              itemBuilder: (context, i) {
                // the page is as wide as its busiest bar needs; a row that is wider than the
                // screen scrolls instead of squeezing its last bar off the edge
                final cw = SheetPainter.contentWidth(box.maxWidth, song, capo,
                    withTab: tab != null);
                return SingleChildScrollView(
                  // a new width is a new row: it opens at its beginning, never mid-bar
                  key: ValueKey('sheet-row-${cw.round()}'),
                  scrollDirection: Axis.horizontal,
                  physics: cw > box.maxWidth
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    width: cw,
                    height: box.maxHeight,
                    child: GestureDetector(
                  // a tap always plays the bar it lands on, in practice too: the player's finger
                  // does the same thing whatever mode the screen is in
                  onTapDown: (details) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final idx = SheetPainter.barIndexAt(
                        details.localPosition, box.size, song, i, capo: capo);
                    if (idx >= 0) onPlayBar(idx);
                  },
                  // correcting a chord is a deliberate act, so it is a long press
                  onLongPressStart: (details) {
                    if (!practice) return;
                    final box = context.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final hit = SheetPainter.chordAt(
                        details.localPosition, box.size, song, i,
                        withTab: tab != null);
                    if (hit != null) onChordTap(hit.$1, hit.$2);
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
                      tab: tab,
                      loopFrom: practice ? loopFrom : null,
                      loopTo: practice ? loopTo : null,
                      corrected: corrected,
                    ),
                    child: const SizedBox.expand(),
                  ),
                  ),
                  ),
                );
              },
            );
          }),
        ),

        // ---------- the shape of the chord under the playhead ----------
        // not on a single line: the chord names there are a guess from one note at a time, and a
        // diagram of a guessed chord is worse than no diagram
        if (tab == null)
          _NeckPanel(
          chord: _chordUnderPlayhead(),
          capo: capo,
          sounding: _soundingUnderPlayhead(),
        ),

        // ---------- footer: legend + transport ----------
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: kRule, width: 1)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
          child: Column(
            children: [
              // seek: tap or drag anywhere on the line
              LayoutBuilder(
                builder: (context, constraints) {
                  final frac = song.duration <= 0
                      ? 0.0
                      : (position / song.duration).clamp(0.0, 1.0);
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
                  Text(s.sheetCapo,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: kInkSoft)),
                  const SizedBox(width: 8),
                  for (var c = 0; c <= 7; c++)
                    GestureDetector(
                      onTap: () => onCapo(c),
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: capo == c ? kAccent : kRule,
                              width: capo == c ? 1.4 : 1),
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
                        s.sheetCapoShape(shapeFor(song.bars.isEmpty ? 'C' : song.bars.first.chord, capo), song.bars.isEmpty ? '' : song.bars.first.chord),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 9,
                            color: kInkSoft),
                      ),
                    )
                  else
                    Builder(
                      builder: (context) {
                        if (song.bars.isEmpty) return const SizedBox.shrink();
                        final best = suggestCapoFor([
                          for (final b in song.bars)
                            for (final p in b.parts) p.chord,
                        ]);
                        if (best.capo <= 0) return const SizedBox.shrink();
                        return GestureDetector(
                          onTap: () => onCapo(best.capo),
                          child: Text(
                            s.sheetBestCapo(best.capo),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 9.5,
                              color: kAccent,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _LegendMark(kind: 0, label: s.sheetConfident),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 1, label: s.sheetMedium),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 2, label: s.sheetUnsure),
                  const Spacer(),
                  Text('fps $fps',
                      style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 10,
                          color: kInkSoft)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => onPractice(!practice),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        border: Border.all(color: practice ? kAccent : kRule, width: practice ? 1.4 : 1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(s.sheetPractice,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 10,
                              color: practice ? kAccent : kInk)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final rate in const [0.6, 0.75, 0.9, 1.0])
                    GestureDetector(
                      onTap: () => onSpeed(rate),
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          border: Border.all(color: speed == rate ? kAccent : kRule, width: speed == rate ? 1.4 : 1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text(rate == 1.0 ? '×1' : '×${rate.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '')}',
                            style: TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 10,
                                color: speed == rate ? kAccent : kInk)),
                      ),
                    ),
                  const Spacer(),
                  if (practice)
                    Text(s.sheetLoop(loopFrom + 1, loopTo + 1),
                        style: TextStyle(
                            fontFamily: 'PlexArabic', fontSize: 10, color: kAccent)),
                ],
              ),
              if (practice)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      _LoopStep(
                        label: s.sheetFrom,
                        value: loopFrom + 1,
                        onMinus: loopFrom > 0 ? () => onLoop(loopFrom - 1, loopTo) : null,
                        onPlus: loopFrom < loopTo ? () => onLoop(loopFrom + 1, loopTo) : null,
                      ),
                      const SizedBox(width: 14),
                      _LoopStep(
                        label: s.sheetTo,
                        value: loopTo + 1,
                        onMinus: loopTo > loopFrom ? () => onLoop(loopFrom, loopTo - 1) : null,
                        onPlus: loopTo < song.bars.length - 1
                            ? () => onLoop(loopFrom, loopTo + 1)
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.sheetLoopHint,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  InkWell(
                    onTap: onToggle,
                    child: Icon(playing ? Icons.pause : Icons.play_arrow,
                        size: 30, color: kInk),
                  ),
                  const SizedBox(width: 6),
                  Text(_fmt(position),
                      style: TextStyle(
                          fontFamily: 'TabMono', fontSize: 12, color: kInk)),
                  Text(' / ',
                      style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 12,
                          color: kInkSoft)),
                  Text(_fmt(song.duration),
                      style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 12,
                          color: kInkSoft)),
                  const Spacer(),
                  Text(s.sheetBar(bar?.index ?? 0),
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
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
    return ((position - start) / (end - start).clamp(0.05, 2.0))
        .clamp(0.0, 1.0);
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
        border: Border.all(
            color: kInk.withValues(alpha: 0.25 + 0.55 * rms),
            width: 1 + rms * 1.4),
      ),
      child: Icon(Icons.mic_none,
          size: 13, color: kInk.withValues(alpha: 0.45 + 0.5 * rms)),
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
        Text(label,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft)),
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

/// One set of measurements for a sheet page, so the painter and the widget that sizes the page
/// agree: a chord line, its diagram directly under it, then the beat marks and the rule. The page
/// One set of measurements for a sheet page: how many bars to a system, how many systems on the
/// page, and one chord type size for the whole sheet. A system is a chord line with its beat marks
/// and rule; nothing else sits in it, so the page carries eight to twelve bars at once.
class _SheetMetrics {
  _SheetMetrics({
    required this.perRow,
    required this.rows,
    required this.slotW,
    required this.chordSize,
    required this.rowH,
  });

  final int perRow;
  final int rows;
  final double slotW;
  final double chordSize;
  final double rowH;

  static const double left = 22.0;
  static const double top = 4.0;
  static const double barNoH = 14.0;

  /// The height one system needs to stay readable.
  static const double rowContent = 96.0;

  /// Room the tab staff takes under the chord line, when there is one.
  static const double tabH = 46.0;

  static _SheetMetrics of(double width, double height, SongAnalysis song,
      {bool withTab = false, int capo = 0}) {
    final perRow = SheetPainter.perRowFor(song, width, capo);
    final slotW = (width - left * 2) / perRow;
    var mostParts = 1;
    for (final b in song.bars) {
      if (b.parts.length > mostParts) mostParts = b.parts.length;
    }
    // One type size for the whole sheet, set by the busiest bar: the largest size at which the
    // widest bar's own chord shapes fit their slot. Measuring 'maj7' alone let a bar of two long
    // shapes overflow its cell, which is what put the last bar's chord past the sheet's edge.
    var chordSize = math.min(34.0, SheetPainter.fitChordSize('maj7', slotW / mostParts - 10));
    while (chordSize > 11 && SheetPainter.widestNeed(song, capo, chordSize) > slotW - 6) {
      chordSize -= 0.5;
    }
    final wanted = (song.bars.length / perRow).ceil();
    final rowNeed = rowContent + (withTab ? tabH : 0.0);
    final fits = (height / rowNeed).floor().clamp(1, 4);
    final rows = math.max(1, math.min(wanted, fits));
    final rowH = math.min(height / rows, 122.0);
    return _SheetMetrics(
      perRow: perRow,
      rows: rows,
      slotW: slotW,
      chordSize: chordSize,
      rowH: rowH,
    );
  }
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
    this.tab,
    this.loopFrom,
    this.loopTo,
    this.corrected = const <String>{},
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

  /// Tab read from the audio, drawn on the same bar grid as the chords. Null on a strummed song.
  final MelodyTab? tab;

  /// The bars practice loops over, when practice is on. The range is drawn on the music, so it is
  /// read off the sheet and not off a label in the footer.
  final int? loopFrom;
  final int? loopTo;

  /// 'bar:part' for every chord the player changed by hand, so the sheet can say which chords are
  /// his and not the analysis'.
  final Set<String> corrected;

  /// Bars on a page. Four when the music is one chord to a bar, three when a bar has to hold four
  /// chords: the type stays the same size and the page holds fewer bars, rather than the other way
  /// round.
  /// How wide the sheet has to be for every bar to keep a readable minimum width.
  ///
  /// A bar's parts are laid out inside its own cell, each at least as wide as its chord name. When
  /// a bar holds three chords that minimum is wider than an equal share of the screen, so the cell
  /// used to spill past the right edge — the last bar of a row lost its chord and its mark. The
  /// sheet is laid out at this width instead, and the row scrolls when it is wider than the screen.
  static double contentWidth(double available, SongAnalysis song, int capo,
      {bool withTab = false}) {
    final perRow = perRowFor(song, available, capo);
    const left = _SheetMetrics.left;
    final screenSlot = (available - left * 2) / perRow;
    // the sheet shrinks its own type until the widest bar fits its cell, so in the ordinary case
    // the sheet is exactly the screen and nothing is cut at either edge
    final widest = widestNeed(song, capo, 11);
    if (widest <= screenSlot - 6) return available;
    // only a bar that cannot be read at the smallest type makes the row wider than the phone
    final exact = left * 2 + widest * perRow;
    return exact + 6;
  }

  /// How many bars a row holds at this width: the usual count, cut down until the widest bar fits
  /// its cell at the smallest readable type. A dense bar gets a wider cell instead of a clipped one.
  static int perRowFor(SongAnalysis song, double width, int capo) {
    var n = barsPerPageFor(song);
    final need = widestNeed(song, capo, 11);
    while (n > 1 && need > (width - _SheetMetrics.left * 2) / n - 6) {
      n--;
    }
    return n;
  }

  static int barsPerPageFor(SongAnalysis song) {
    var most = 1;
    for (final b in song.bars) {
      final n = b.parts.length;
      if (n > most) most = n;
    }
    return most >= 4 ? 3 : 4;
  }

  /// Which chord of which bar sits under a tap: the bar comes from the same grid the painter uses,
  /// then the segment inside the bar from where along the slot the finger landed.
  static (int bar, int part)? chordAt(Offset p, Size size, SongAnalysis song, int page,
      {bool withTab = false, int capo = 0}) {
    final bar = barIndexAt(p, size, song, page, withTab: withTab, capo: capo);
    if (bar < 0 || bar >= song.bars.length) return null;
    final m = _SheetMetrics.of(size.width, size.height, song, withTab: withTab, capo: capo);
    const left = _SheetMetrics.left;
    final row = (p.dy / m.rowH).floor();
    final pageStart = page * m.perRow * m.rows;
    final local = bar - pageStart;
    if (local < 0) return null;
    final col = local % m.perRow;
    if (row != local ~/ m.perRow) return null;
    final x0 = left + col * m.slotW;
    final bars = song.bars[bar];
    final span = math.max(0.05, bars.end - bars.start);
    final f = ((p.dx - x0) / m.slotW).clamp(0.0, 1.0);
    final parts = bars.parts;
    for (var i = 0; i < parts.length; i++) {
      final f0 = ((parts[i].start - bars.start) / span).clamp(0.0, 1.0);
      final f1 = ((parts[i].end - bars.start) / span).clamp(0.0, 1.0);
      if (f >= f0 - 0.02 && f < f1 + 0.02) return (bar, i);
    }
    return (bar, 0);
  }

  /// How many pages the song needs at this size: systems of bars, not one wall of slivers.
  static int pageCount(SongAnalysis song, Size size,
      {bool withTab = false, int capo = 0}) {
    final m = _SheetMetrics.of(size.width, size.height, song, withTab: withTab, capo: capo);
    return (song.bars.length / (m.perRow * m.rows)).ceil().clamp(1, 9999);
  }

  /// Which bar sits under a tap on this page.
  static int barIndexAt(Offset p, Size size, SongAnalysis song, int page,
      {bool withTab = false, int capo = 0}) {
    final m = _SheetMetrics.of(size.width, size.height, song, withTab: withTab, capo: capo);
    const left = _SheetMetrics.left;
    final right = size.width - left;
    if (p.dx < left || p.dx > right) return -1;
    final row = (p.dy / m.rowH).floor();
    if (row < 0 || row >= m.rows) return -1;
    final col = ((p.dx - left) / m.slotW).floor().clamp(0, m.perRow - 1);
    final idx = page * m.perRow * m.rows + row * m.perRow + col;
    return idx < song.bars.length ? idx : -1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // the beat moves the page itself, not one element: fast attack, quick settle,
    // stronger on the downbeat
    if (playing) {
      final lift =
          math.pow(1 - beatPhase, 3).toDouble() * (isDownbeat ? 3.4 : 1.6);
      canvas.translate(0, -lift);
    }

    final m = _SheetMetrics.of(size.width, size.height, song, withTab: tab != null, capo: capo);
    final pageStart = page * m.perRow * m.rows;
    if (pageStart >= song.bars.length) return;

    for (var r = 0; r < m.rows; r++) {
      final rowStart = pageStart + r * m.perRow;
      if (rowStart >= song.bars.length) break;
      final rowEnd = math.min(rowStart + m.perRow, song.bars.length);
      canvas.save();
      canvas.translate(0, r * m.rowH);
      _paintRow(
          canvas, song.bars.sublist(rowStart, rowEnd), rowStart, m, size.width);
      canvas.restore();
    }
    _paintLoop(canvas, m, size, pageStart);
  }

  /// The practice loop on the music: a wash under the bars in the range and a bracket along their
  /// foot, so the eye sees where the loop starts and ends without reading a number.
  void _paintLoop(Canvas canvas, _SheetMetrics m, Size size, int pageStart) {
    final from = loopFrom;
    final to = loopTo;
    if (from == null || to == null || to < from) return;
    const left = _SheetMetrics.left;
    final wash = Paint()..color = kAccent.withValues(alpha: 0.07);
    final foot = Paint()
      ..color = kAccent
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var i = from; i <= to; i++) {
      if (i < pageStart || i >= pageStart + m.perRow * m.rows) continue;
      final local = i - pageStart;
      final row = local ~/ m.perRow;
      final col = local % m.perRow;
      final x = left + col * m.slotW;
      final y = row * m.rowH;
      canvas.drawRect(Rect.fromLTWH(x + 2, y + 4, m.slotW - 4, m.rowH - 14), wash);
      canvas.drawLine(Offset(x + 5, y + m.rowH - 9), Offset(x + m.slotW - 5, y + m.rowH - 9), foot);
    }
  }

  /// Adjacent parts that name the same chord, joined into one.
  static List<BarChord> _sameChordMerged(List<BarChord> parts) {
    if (parts.length < 2) return parts;
    final out = <BarChord>[];
    for (final p in parts) {
      if (out.isNotEmpty && out.last.chord == p.chord) {
        out[out.length - 1] = BarChord(
            start: out.last.start, end: p.end, chord: p.chord, confidence: p.confidence);
      } else {
        out.add(p);
      }
    }
    return out;
  }

  /// One system: bar numbers, the bar's chords at the sheet's one type size, the hairline between
  /// two chords of a bar, the beat marks and the rule.
  void _paintRow(Canvas canvas, List<Bar> bars, int rowStart, _SheetMetrics m,
      double width) {
    const left = _SheetMetrics.left;
    final right = width - left;
    const top = _SheetMetrics.top;
    const barNoH = _SheetMetrics.barNoH;
    final slotW = m.slotW;
    final sheetChordSize = m.chordSize;
    final ruleY = m.rowH - 18;
    final overrideOn = bars.any((b) => b.degree != null);
    final tabH = tab == null ? 0.0 : _SheetMetrics.tabH;
    const bandTop = top + barNoH;
    final bandH = math.max(24.0, ruleY - bandTop - 10 - tabH);

    for (var b = 0; b < bars.length; b++) {
      final bar = bars[b];
      final x0 = left + b * slotW;
      final barReveal = ((reveal - b * 0.06) / 0.4).clamp(0.0, 1.0);

      // bar number
      final no = TextPainter(
        text: TextSpan(
          text: '${bar.index}',
          style: TextStyle(
              fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      no.paint(canvas, Offset(x0 + 2, top));

      // The row above the bars is bar numbers and nothing else: two bare numbers on one line read
      // as two bar numbers. The degree is printed beside the chord it belongs to, below.

      // the chords of this bar, all at the sheet's one type size. On a single line the tab is
      // the chart: a chord name guessed from one note at a time would be noise, so it is not drawn.
      if (tab != null) {
        canvas.drawLine(
          Offset(x0 + slotW - 1, bandTop),
          Offset(x0 + slotW - 1, ruleY),
          Paint()
            ..strokeWidth = 0.9
            ..color = kInk.withValues(alpha: 0.35),
        );
        continue;
      }
      // Two adjacent slices of the same chord are one chord on the sheet, whichever stage put them
      // there: a re-cut bar that spans two bars of Am7 must not print Am7 twice.
      final parts = _sameChordMerged(bar.parts);
      final barSpan = math.max(0.05, bar.end - bar.start);
      // Lay the bar's chords out inside its own cell. Each chord's width follows its share of the
      // bar, but never less than its own name needs: the shortfall comes out of the longest part,
      // so a chord that sounds for a fifth of a bar is still readable and the divider between two
      // chords stays close to where the harmony actually moved. A chord can never spill past the
      // bar line into a cell of its own.
      final labels = <TextPainter>[];
      final widths = <double>[];
      final starts = <double>[];
      final mins = <double>[];
      final props = <double>[];
      var sumMin = 0.0;
      var sumExtra = 0.0;
      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final byHand = corrected.contains('${bar.index}:$pi');
        labels.add(TextPainter(
          text: TextSpan(
            text: shapeFor(part.chord, capo),
            style: TextStyle(
              fontFamily: 'Amiri',
              fontWeight: FontWeight.w700,
              fontSize: sheetChordSize,
              color: byHand
                  ? kAccent.withValues(alpha: 0.12 + 0.88 * barReveal)
                  : kInk.withValues(alpha: 0.12 + 0.88 * barReveal),
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout());
        final f0 = ((part.start - bar.start) / barSpan).clamp(0.0, 1.0);
        final f1 = ((part.end - bar.start) / barSpan).clamp(0.0, 1.0);
        final minW = labels[pi].width + 6;
        final prop = (f1 - f0) * slotW;
        mins.add(minW);
        props.add(prop);
        sumMin += minW;
        sumExtra += math.max(0.0, prop - minW);
      }
      for (var pi = 0; pi < parts.length; pi++) {
        final spare = slotW - sumMin;
        if (spare > 0 && sumExtra > 0) {
          final extra = math.max(0.0, props[pi] - mins[pi]);
          widths.add(mins[pi] + extra * spare / sumExtra);
        } else if (spare > 0) {
          widths.add(mins[pi] + spare / parts.length);
        } else {
          widths.add(props[pi]);
        }
        starts.add(pi == 0 ? x0 : starts[pi - 1] + widths[pi - 1]);
      }

      // Which chord is sounding right now, decided once for the bar: the last part that has
      // started, not the one whose range happens to contain the playhead. A part with a gap after
      // it (or a boundary the floats land beside) used to leave the playhead on no chord at all,
      // and the pen circle skipped those chords while the music kept playing.
      var currentPart = -1;
      // the bar the playhead is in, and only that one: the first bar also counts before its own
      // start, because a chart rarely begins at exactly zero
      final isCurrentBar = (position >= bar.start && position < bar.end) ||
          (identical(bar, song.bars.first) && position < bar.start);
      if (isCurrentBar) {
        for (var i = 0; i < parts.length; i++) {
          if (position >= parts[i].start) currentPart = i;
        }
        if (currentPart < 0) currentPart = 0;
      }
      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final px0 = starts[pi];
        final pw = widths[pi];
        final displayChord = shapeFor(part.chord, capo);
        final byHand = corrected.contains('${bar.index}:$pi');
        var chord = labels[pi];
        if (chord.width > pw - 2) {
          // only when the bar is too full for the sheet's one type size: shrink this label to fit
          chord = TextPainter(
            text: TextSpan(
              text: displayChord,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: math.max(7.0, sheetChordSize * (pw - 2) / chord.width),
                color: byHand
                    ? kAccent.withValues(alpha: 0.12 + 0.88 * barReveal)
                    : kInk.withValues(alpha: 0.12 + 0.88 * barReveal),
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
        }
        final cx = px0 + (pw - chord.width) / 2;
        final cy = bandTop + (bandH - chord.height) / 2;
        chord.paint(canvas, Offset(cx, cy));

        // The chosen key, said where it applies: a degree numeral beside the chord it describes,
        // or a mark for a chord that is not in the mode at all. Without the mark the header would
        // claim C minor over chords that do not belong to it.
        if (overrideOn) {
          final deg0 = part.degree ?? bar.degree;
          final mark = deg0 != null ? '$deg0' : '✳';
          final deg = TextPainter(
            text: TextSpan(
              text: mark,
              style: TextStyle(
                fontFamily: deg0 != null ? 'TabMono' : 'PlexArabic',
                fontSize: 9,
                color: kAccent.withValues(alpha: 0.35 + 0.65 * barReveal),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          // beside the chord when the cell has room, otherwise just above its top corner: a
          // squeezed bar must still say whether its chord is in the mode
          final beside = pw > chord.width + 12;
          // never on the bar line: the mark sits inside the cell it belongs to
          final fallbackX =
              math.max(px0 + 1, math.min(cx + chord.width - deg.width - 2, px0 + pw - deg.width - 3));
          deg.paint(canvas,
              beside ? Offset(cx + chord.width + 3, cy + 3) : Offset(fallbackX, cy - 7));
        }

        if (capo > 0) {
          final sounding = TextPainter(
            text: TextSpan(
              text: part.chord,
              style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 9,
                  color: kInkSoft.withValues(alpha: 0.85)),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          sounding.paint(
              canvas,
              Offset(cx + (chord.width - sounding.width) / 2,
                  cy + chord.height - 2));
        }

        // confidence underline under the chord, where there is room for it to mean something
        final markW = math.min(chord.width, pw - 10);
        final markX = cx + (chord.width - markW) / 2;
        final markY = cy + chord.height + 2;
        final band = part.confidence >= 0.62
            ? ConfidenceBand.sure
            : part.confidence >= 0.42
                ? ConfidenceBand.unsure
                : ConfidenceBand.guessing;
        if (byHand) {
          // a pen tick beside it: the chord is the player's, not the analysis', and it says so
          // without relying on colour
          final pen = Paint()
            ..color = kAccent.withValues(alpha: 0.25 + 0.75 * barReveal)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round;
          final tx = math.max(px0 + 3, cx - 8);
          canvas.drawLine(Offset(tx, cy + 2), Offset(tx + 4, cy + 6), pen);
          canvas.drawLine(Offset(tx + 4, cy + 6), Offset(tx + 11, cy - 3), pen);
        } else if (pw >= 34) {
          _confidenceMark(canvas, Offset(markX, markY), markW, band, barReveal);
        }

        // hand-drawn circle around the chord being played, or the one just tapped
        final isTapped = bar.index - 1 == tappedBar;
        // the circle marks the chord the playhead is on, playing or not: a paused sheet still
        // shows where you are
        if (pi == currentPart || (isTapped && pi == 0)) {
          _pencilCircle(
              canvas,
              Rect.fromLTWH(
                  cx - 6, cy - 4, chord.width + 12, chord.height + 6));
        }

        // a hairline between two chords of the same bar, so the split is visible even in ink
        if (pi > 0) {
          canvas.drawLine(
            Offset(px0, bandTop),
            Offset(px0, ruleY),
            Paint()
              ..strokeWidth = 0.6
              ..color = kInk.withValues(alpha: 0.18),
          );
        }
      }

      // barline
      canvas.drawLine(
        Offset(x0 + slotW - 1, bandTop),
        Offset(x0 + slotW - 1, ruleY),
        Paint()
          ..strokeWidth = 0.9
          ..color = kInk.withValues(alpha: 0.35),
      );
    }

    // the tab read from the audio, on the same grid: six lines, one number per note, the string
    // given by the line it sits on, and a stem wherever a number had to move so two notes close
    // together still read as two notes on two strings
    if (tab != null) {
      final tabTop = bandTop + (bandH - 35) / 2 + 6;
      for (var i = 0; i < 6; i++) {
        canvas.drawLine(
          Offset(left, tabTop + i * 7),
          Offset(right, tabTop + i * 7),
          Paint()
            ..strokeWidth = 0.5
            ..color = kInk.withValues(alpha: 0.20),
        );
      }
      // Notes grouped by the bar they belong to, so each bar's notes can be laid out inside its
      // own slot. A bar whose notes land within a few pixels of each other (a pickup, or a fast
      // run) spreads them evenly across the bar instead of stacking them on the bar line, where
      // they collided with the bar number and with each other.
      const minGap = 10.5;
      final byBar = <int, List<MelodyTabNote>>{};
      for (final n in tab!.notes) {
        var idx = song.bars.indexWhere((b) => n.start >= b.start && n.start < b.end);
        if (idx < 0 && song.bars.isNotEmpty && n.start < song.bars.first.start) idx = 0;
        if (idx < 0) continue;
        if (idx < rowStart || idx >= rowStart + bars.length) continue;
        byBar.putIfAbsent(idx, () => <MelodyTabNote>[]).add(n);
      }
      for (final entry in byBar.entries) {
        final idx = entry.key;
        final notes = entry.value;
        final bar = song.bars[idx];
        final barLeft = left + (idx - rowStart) * slotW;
        final offsets = <double>[];
        for (final n in notes) {
          var frac = ((n.start - bar.start) / (bar.end - bar.start)).clamp(0.0, 1.0);
          final pickup = n.start < song.bars.first.start;
          if (pickup) {
            final earliest = tab!.notes.first.start;
            final span = math.max(0.001, song.bars.first.start - earliest);
            frac = 0.06 + 0.24 * ((n.start - earliest) / span).clamp(0.0, 1.0);
          }
          offsets.add(frac * slotW);
        }
        var tight = false;
        for (var i = 1; i < offsets.length; i++) {
          if (offsets[i] - offsets[i - 1] < minGap) tight = true;
        }
        final cannotFit = notes.length * minGap > slotW - 8;
        if (tight && !cannotFit) {
          final step = (slotW - 8) / notes.length;
          for (var i = 0; i < offsets.length; i++) {
            offsets[i] = 4 + (i + 0.5) * step;
          }
        }
        for (var i = 0; i < notes.length; i++) {
          final n = notes[i];
          final x = barLeft + offsets[i];
          final y = tabTop + n.string * 7;
          // only when even spreading still cannot separate them: lift alternate notes and stem them
          final crowded = cannotFit && i > 0 && (offsets[i] - offsets[i - 1]).abs() < minGap;
          final label = TextPainter(
            text: TextSpan(
              text: '${n.fret}',
              style: TextStyle(
                fontFamily: 'TabMono',
                fontSize: 8.5,
                color: n.onsetCertain
                    ? kInk.withValues(alpha: 0.85)
                    : kInkSoft.withValues(alpha: 0.9),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final tx = x - label.width / 2;
          final ty = crowded ? y - 15 : y - 9;
          if (crowded) {
            canvas.drawLine(
              Offset(x, ty + label.height),
              Offset(x, y),
              Paint()
                ..strokeWidth = 0.5
                ..color = kInk.withValues(alpha: 0.45),
            );
          }
          label.paint(canvas, Offset(tx, ty));
          if (!n.onsetCertain) {
            // an open circle around the number: this note is there, but nothing in the recording
            // says exactly where it starts, so it does not look like the notes that do
            canvas.drawCircle(
              Offset(x, ty + label.height / 2),
              label.width / 2 + 3.2,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.3
                ..color = kAccent,
            );
          }
        }
      }
    }

    // beat marks just above the rule, for the beats that fall in this system
    final stampReveal = ((reveal - 0.45) / 0.3).clamp(0.0, 1.0);
    if (stampReveal > 0) {
      for (var i = 0; i < song.beats.length; i++) {
        final t = song.beats[i];
        final idx = song.bars.indexWhere((b) => t >= b.start && t < b.end);
        if (idx < rowStart || idx >= rowStart + bars.length) continue;
        final local = ((stampReveal * song.beats.length) - i).clamp(0.0, 1.0);
        if (local <= 0) continue;
        final bar = song.bars[idx];
        final bx = left +
            (idx - rowStart) * slotW +
            ((t - bar.start) / (bar.end - bar.start)) * slotW;
        final h = 7 * Curves.easeOutBack.transform(local);
        canvas.drawLine(
          Offset(bx, ruleY - 2),
          Offset(bx, ruleY - 2 - h),
          Paint()
            ..strokeWidth = (i % 4 == 0) ? 1.4 : 0.9
            ..color = kInk.withValues(alpha: 0.5 * local),
        );
      }
    }

    // system rule
    canvas.drawLine(
      Offset(left, ruleY),
      Offset(right, ruleY),
      Paint()
        ..strokeWidth = 1.1
        ..color = kInk.withValues(alpha: 0.5),
    );

    // playhead: a pencil line down the current bar, when it is in this system
    final currentIdx =
        song.bars.indexWhere((b) => position >= b.start && position < b.end);
    if (currentIdx >= rowStart && currentIdx < rowStart + bars.length) {
      final bar = song.bars[currentIdx];
      final frac =
          ((position - bar.start) / (bar.end - bar.start)).clamp(0.0, 1.0);
      final x = left + (currentIdx - rowStart) * slotW + frac * slotW;
      canvas.drawLine(
        Offset(x, top),
        Offset(x, ruleY),
        Paint()
          ..strokeWidth = 1.4
          ..color = kAccent.withValues(alpha: 0.85),
      );
    }
  }

  /// The largest type size at which the widest chord name fits a slot [maxWidth] wide.
  /// How wide the widest bar is at [size]: every chord shape in it, plus the gap between them.
  static double widestNeed(SongAnalysis song, int capo, double size) {
    var widest = 0.0;
    for (final b in song.bars) {
      var need = 0.0;
      for (final part in b.parts) {
        final tp = TextPainter(
          text: TextSpan(
            text: shapeFor(part.chord, capo),
            style: TextStyle(
                fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: size),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        need += tp.width + 6;
      }
      if (need > widest) widest = need;
    }
    return widest;
  }

  static double fitChordSize(String widest, double maxWidth) {
    var size = 34.0;
    while (size > 11) {
      final tp = TextPainter(
        text: TextSpan(
            text: widest,
            style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: size)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (tp.width <= maxWidth) break;
      size -= 1;
    }
    return size;
  }

  /// A chord diagram, at the size a chord chart is actually read: a nut, four or five fret
  /// spaces, six strings, a dot on each fingered note, a ring for an open string and a cross for a
  /// muted one. The chord under the playhead is in pencil red; the others are in ink.
  void _confidenceMark(Canvas canvas, Offset at, double width,
      ConfidenceBand band, double reveal) {
    final p = Paint()
      ..color = kInk.withValues(alpha: 0.55 * reveal)
      ..strokeWidth = 1.2;
    switch (band) {
      case ConfidenceBand.sure:
        canvas.drawLine(at, Offset(at.dx + width, at.dy), p);
      case ConfidenceBand.unsure:
        for (var x = 0.0; x < width; x += 5) {
          canvas.drawLine(Offset(at.dx + x, at.dy),
              Offset(at.dx + math.min(x + 2.8, width), at.dy), p);
        }
      case ConfidenceBand.guessing:
        for (var x = 1.0; x < width; x += 5) {
          canvas.drawCircle(Offset(at.dx + x, at.dy), 1.0,
              Paint()..color = kInk.withValues(alpha: 0.55 * reveal));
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

/// A chord diagram at the size a chord chart is read: a nut, four or five fret spaces, six
/// strings, a filled dot per fingered note, a ring for an open string and a cross for a muted one.
/// Low E on the left, thin e on the right.
void _drawNeck(
    Canvas canvas, Rect area, List<int?> shape, double reveal, bool isActive) {
  final fretted = [
    for (final f in shape)
      if (f != null && f > 0) f
  ];
  final top = fretted.isEmpty ? 0 : fretted.reduce(math.min);
  final bottom = fretted.isEmpty ? 3 : fretted.reduce(math.max);
  final fromFret = bottom <= 4 ? 0 : top - 1;
  final shown = (bottom - fromFret + 1).clamp(4, 5);
  final fh = area.height / shown;
  final dx = area.width / 5;
  final ink = kInk.withValues(alpha: 0.2 + (isActive ? 0.65 : 0.4) * reveal);
  final wire = ink.withValues(alpha: ink.a * 0.55);
  final dot =
      (isActive ? kAccent : kInk).withValues(alpha: 0.35 + 0.55 * reveal);

  canvas.drawLine(
    Offset(area.left - 1.5, area.top),
    Offset(area.right + 1.5, area.top),
    Paint()
      ..strokeWidth = 2.2
      ..color = ink
      ..strokeCap = StrokeCap.round,
  );
  for (var k = 1; k <= shown; k++) {
    final y = area.top + k * fh;
    canvas.drawLine(
        Offset(area.left, y),
        Offset(area.right, y),
        Paint()
          ..strokeWidth = 0.6
          ..color = wire);
  }
  for (var i = 0; i < 6; i++) {
    final x = area.right - i * dx; // thin e on the right, low E on the left
    canvas.drawLine(
        Offset(x, area.top),
        Offset(x, area.top + shown * fh),
        Paint()
          ..strokeWidth = 0.6
          ..color = wire);
  }

  final r = math.min(dx * 0.40, fh * 0.30);
  for (var i = 0; i < 6; i++) {
    final fret = shape[i];
    final x = area.right - i * dx;
    final markerY = area.top - fh * 0.42;
    if (fret == null) {
      final c = r * 0.8;
      final p = Paint()
        ..strokeWidth = 1.0
        ..color = ink;
      canvas.drawLine(
          Offset(x - c, markerY - c), Offset(x + c, markerY + c), p);
      canvas.drawLine(
          Offset(x + c, markerY - c), Offset(x - c, markerY + c), p);
      continue;
    }
    if (fret == 0) {
      canvas.drawCircle(
          Offset(x, markerY),
          r * 0.85,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0);
      continue;
    }
    final y = area.top + (fret - fromFret - 0.5) * fh;
    canvas.drawCircle(Offset(x, y), r, Paint()..color = dot);
  }
}

/// The shape of the chord under the playhead, in one panel above the transport. This is the thing a
/// player looks at while playing, so it gets the room that per-bar diagrams used to spend.
class _NeckPanel extends StatelessWidget {
  const _NeckPanel(
      {required this.chord, required this.capo, required this.sounding});

  final String chord;
  final int capo;
  final String sounding;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: kRule, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(chord,
                    style: TextStyle(
                        fontFamily: 'Amiri',
                        fontWeight: FontWeight.w700,
                        fontSize: 30,
                        color: kInk)),
                const SizedBox(height: 2),
                Text(
                  capo > 0
                      ? s.sheetCapoShapeSounding(sounding)
                      : s.sheetChordUnderCursor,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 78,
            height: 104,
            child: CustomPaint(painter: _NeckPanelPainter(chord)),
          ),
        ],
      ),
    );
  }
}

class _NeckPanelPainter extends CustomPainter {
  _NeckPanelPainter(this.chord);
  final String chord;

  @override
  void paint(Canvas canvas, Size size) {
    final h = math.min(size.height - 18, 84.0);
    final w = math.min(size.width - 4, h / 1.32);
    final rect = Rect.fromLTWH((size.width - w) / 2, 16, w, h);
    _drawNeck(canvas, rect, voicingFor(chord), 1.0, true);
  }

  @override
  bool shouldRepaint(covariant _NeckPanelPainter old) => old.chord != chord;
}
