import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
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
import 'audio_tab_screen.dart';
import 'band_screen.dart';
import 'key_sheet.dart';
import 'tuner_screen.dart';

// The musician's notebook: warm paper, ink, one pencil accent.
// The palette lives in lib/theme/palette.dart and follows the mode; it is re-exported here because
// every screen already imports its colours from this file.
import '../theme/palette.dart';

export '../theme/palette.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

part 'song/song_key_corrections.dart';
part 'song/song_playback.dart';
part 'song/loop_step.dart';
part 'song/notebook.dart';
part 'song/notebook_sections.dart';
part 'song/sheet_marks.dart';
part 'song/sheet_painter.dart';
part 'song/sheet_row_painter.dart';
part 'song/seek_neck.dart';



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
  void _update(VoidCallback fn) => setState(fn);

  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _chordPlayer = AudioPlayer();
  final AudioPlayer _clickPlayer = AudioPlayer();
  static final Uint8List _clickAccentWav = ChordSynth.click(accent: true);
  static final Uint8List _clickBeatWav = ChordSynth.click(accent: false);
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

  final _PlaybackClock _clock = _PlaybackClock();
  int _tappedBar = -1;
  String _lastChord = '';
  int _lastClickBeat = -1;
  int _framesThisSecond = 0;
  double _fpsWindowStart = 0;
  double _lastTick = 0;
  bool _playing = false;
  bool _metronome = false;

  double get _position => _clock.position;
  set _position(double value) => _clock.position = value;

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
  int _barsPerPage = 6;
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
        _refreshClockSnapshot();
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
      _refreshClockSnapshot();
      await _safeRestore();
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
      _refreshClockSnapshot();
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
      _refreshClockSnapshot();
      await _safeRestore();
      if (widget.revealOnStart) _reveal.forward();
      await _restoreKey();
      _refreshClockSnapshot();
      await _runStartHooks();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }


  @override
  void dispose() {
    _posSub?.cancel();
    _doneSub?.cancel();
    _ticker.dispose();
    _clock.dispose();
    _pageCtrl.dispose();
    _reveal.dispose();
    _landing.dispose();
    _player.dispose();
    _chordPlayer.dispose();
    _clickPlayer.dispose();
    super.dispose();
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
                  : _Notebook(
                      song: song,
                      tab: _tab,
                      tabOffered: widget.initialTabOffered,
                      clock: _clock,
                      revealAnim: _reveal,
                      landingAnim: _landing,
                      reduceMotion: reduceMotion,
                      practice: _practice,
                      metronome: _metronome,
                      onMetronome: (on) => setState(() {
                        _metronome = on;
                        _lastClickBeat = -1;
                      }),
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
                      playing: _playing,
                      onToggle: _toggle,
                      tappedBar: _tappedBar,
                      onPlayBar: _playBar,
                      onSeek: _seek,
                      capo: _capo,
                      onCapo: (c) {
                        setState(() => _capo = c);
                        _refreshClockSnapshot();
                      },
                      detectedLabel: _detected?.label ?? '',
                      overrideActive: _keyOverride != null,
                      onKey: _chooseKey,
                      onKeyReset: _keyOverride == null ? null : _chooseKey,
                      gridLabel: s.sheetBars(_beatsPerBar),
                      gridUnsure: (widget.gridConfidenceOverride ??
                              song.tempoConfidence) <
                          0.45,
                      onTempo: () {
                        setState(() {
                          // tap to change the reading: four to the bar, then twice as long, then
                          // half as long, then back. Tapping, because a guitarist counts by ear.
                          _beatsPerBar = _beatsPerBar == 4
                              ? 8
                              : _beatsPerBar == 8
                                  ? 2
                                  : 4;
                        });
                        _refreshClockSnapshot();
                      },
                      onDownbeat: (d) {
                        setState(() {
                          final next = _firstDownbeat + d;
                          _firstDownbeat = next < 0 ? 0 : (next > 3 ? 3 : next);
                        });
                        _refreshClockSnapshot();
                      },
                      pageCtrl: _pageCtrl,
                      page: _page,
                      onPage: (p) => setState(() => _page = p),
                      onBarsPerPage: (n) => _barsPerPage = n,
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
                      onOpenAudioTab: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AudioTabScreen(
                              initialAudioPath: widget.audioPath,
                              initialTitle: song.title,
                              autoDemo: widget.audioPath == null,
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }
}
