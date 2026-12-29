import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:record/record.dart';

import '../analysis/decode_guard.dart';
import '../analysis/platform_audio.dart';
import '../audio/pitch_window.dart';
import '../audio/tab_synth.dart';
import '../l10n/strings.dart';
import '../tab/audio_tab_engine.dart';
import '../tab/tab.dart' as tablib;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

part 'audio_tab/audio_tab_painter.dart';
part 'audio_tab/audio_tab_controls.dart';
part 'audio_tab/audio_tab_playback.dart';

/// Interactive Audio-to-Tab Studio:
///  * Record live guitar, oud, bass, or vocal humming straight from the mic
///  * Or pick any audio file (MP3/M4A/WAV/OGG/FLAC) from the phone
///  * Or launch a built-in acoustic Nahawand demo riff in 1 tap
///  * Inspect, audition, edit fret positions, slow down playback, and export ASCII tablature.
class AudioTabScreen extends StatefulWidget {
  const AudioTabScreen({
    super.key,
    this.initialAudioPath,
    this.initialTitle,
    this.autoDemo = false,
  });

  final String? initialAudioPath;
  final String? initialTitle;
  final bool autoDemo;

  @override
  State<AudioTabScreen> createState() => _AudioTabScreenState();
}

class _AudioTabScreenState extends State<AudioTabScreen> with TickerProviderStateMixin {
  void _update(VoidCallback fn) => setState(fn);

  static const int _micSampleRate = 22050;
  static const _noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  AudioRecorder? _recorder;
  AudioPlayer? _player;
  AudioPlayer? _auditionPlayer;
  final ScrollController _tabScroll = ScrollController();
  final _TabClock _clock = _TabClock();
  final CaptureWindow _liveCapture = CaptureWindow(size: 2048);

  late final Ticker _playTicker;
  StreamSubscription<Uint8List>? _micSub;
  StreamSubscription<void>? _doneSub;
  Timer? _recTimer;

  final List<double> _recordedSamples = <double>[];
  Float64List? _pcm;
  String? _sourceLabel;
  String? _errorMsg;
  AudioTabOptions _options = const AudioTabOptions();
  AudioTabResult? _tab;

  bool _recording = false;
  bool _transcribing = false;
  bool _playing = false;
  bool _loop = false;
  bool _showAscii = false;
  double _speed = 1.0;
  double _recordSec = 0.0;
  double _liveLevel = 0.0;
  String? _liveNoteLabel;
  int? _selectedNote;
  double _lastTickSec = 0.0;
  int _jobGen = 0;

  static const double _pxPerSec = 108.0;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final p = AudioPlayer();
    _player = p;
    _doneSub = p.onPlayerComplete.listen((_) {
      if (!mounted) return;
      if (_loop && _tab != null && _tab!.notes.isNotEmpty) {
        _startTabPlayback(fromStart: true);
      } else {
        _stopPlayback();
      }
    });
    return p;
  }

  AudioPlayer _ensureAuditionPlayer() => _auditionPlayer ??= AudioPlayer();

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  @override
  void initState() {
    super.initState();
    _playTicker = createTicker(_onPlayTick);

    if (widget.initialAudioPath != null && widget.initialAudioPath!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _decodeAndTranscribeFile(
            widget.initialAudioPath!,
            widget.initialTitle ?? widget.initialAudioPath!.split('/').last,
          );
        }
      });
    } else if (widget.autoDemo) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadDemoRiff();
      });
    }
  }

  @override
  void dispose() {
    _jobGen++;
    _recTimer?.cancel();
    _micSub?.cancel();
    _doneSub?.cancel();
    _playTicker.dispose();
    _recorder?.dispose();
    _player?.dispose();
    _auditionPlayer?.dispose();
    _tabScroll.dispose();
    _clock.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    await _stopPlayback();
    final s = L10n.of(context);
    try {
      final rec = _ensureRecorder();
      final ok = await rec.hasPermission();
      if (!ok) {
        setState(() => _errorMsg = s.tunerMicNeeded);
        return;
      }
      _recordedSamples.clear();
      _liveCapture.clear();
      final stream = await rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _micSampleRate,
        numChannels: 1,
      ));
      setState(() {
        _recording = true;
        _errorMsg = null;
        _recordSec = 0.0;
        _liveLevel = 0.0;
        _liveNoteLabel = null;
        _sourceLabel = s.audioTabRecord;
      });
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted || !_recording) return;
        setState(() => _recordSec += 0.2);
        // Cap live mic buffer at 60 seconds so memory stays bounded.
        if (_recordSec >= 60.0) _stopRecording();
      });
      _micSub = stream.listen(_onMicChunk, onError: (_) {
        if (mounted) {
          setState(() => _errorMsg = s.tunerMicErrorGeneric);
          _stopRecording();
        }
      });
    } catch (_) {
      if (mounted) setState(() => _errorMsg = s.tunerMicErrorGeneric);
    }
  }

  void _onMicChunk(Uint8List bytes) {
    final samples = Int16List.view(bytes.buffer, bytes.offsetInBytes, bytes.length ~/ 2);
    if (samples.isEmpty) return;
    var sumSq = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i] / 32768.0;
      _recordedSamples.add(v);
      sumSq += v * v;
    }
    final rms = math.sqrt(sumSq / samples.length);
    final win = _liveCapture.add(samples);
    String? note;
    if (win != null && rms > 0.015) {
      final hz = estimatePitch(win, _micSampleRate);
      if (hz != null && hz > 40 && hz < 1300) {
        final midi = (69 + 12 * (math.log(hz / 440.0) / math.ln2)).round();
        note = '${_noteNames[midi % 12]}${midi ~/ 12 - 1}';
      }
    }
    if (mounted) {
      setState(() {
        _liveLevel = (rms * 5.0).clamp(0.0, 1.0);
        if (note != null) _liveNoteLabel = note;
      });
    }
  }

  Future<void> _stopRecording() async {
    _recTimer?.cancel();
    _recTimer = null;
    await _micSub?.cancel();
    _micSub = null;
    try {
      await _recorder?.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _recording = false);
    if (_recordedSamples.length < 2205) {
      setState(() => _errorMsg = L10n.of(context).audioTabNoNotes);
      return;
    }
    _pcm = Float64List.fromList(_recordedSamples);
    await _runTranscribe();
  }

  Future<void> _pickAudioFile() async {
    await _stopPlayback();
    final s = L10n.of(context);
    try {
      final picked = await PlatformAudio.pickAudio();
      if (picked == null || !mounted) return;
      await _decodeAndTranscribeFile(picked.path, picked.name);
    } catch (_) {
      if (mounted) setState(() => _errorMsg = s.analyseCannotOpenFiles);
    }
  }

  Future<void> _decodeAndTranscribeFile(String path, String name) async {
    final s = L10n.of(context);
    setState(() {
      _transcribing = true;
      _errorMsg = null;
      _sourceLabel = name;
    });
    try {
      final f32 = await PlatformAudio.decodePcm(path, targetRate: _micSampleRate);
      if (!mounted) return;
      final problem = checkDecoded(f32);
      if (problem != null) {
        setState(() {
          _transcribing = false;
          _errorMsg = s.audioTabNoNotes;
        });
        return;
      }
      final pcm = Float64List(f32.length);
      for (var i = 0; i < f32.length; i++) {
        pcm[i] = f32[i];
      }
      _pcm = pcm;
      await _runTranscribe();
    } catch (_) {
      if (mounted) {
        setState(() {
          _transcribing = false;
          _errorMsg = s.analyseCannotRead;
        });
      }
    }
  }

  Future<void> _loadDemoRiff() async {
    await _stopPlayback();
    final s = L10n.of(context);
    final poly = _options.mode == TabTranscriptionMode.polyphonic;
    setState(() {
      _sourceLabel = '${s.audioTabDemo} (${poly ? s.audioTabModePoly : s.audioTabModeMelody})';
      _errorMsg = null;
    });
    _pcm = TabSynth.demoRiffPcm(polyphonic: poly);
    await _runTranscribe();
  }

  Future<void> _updateOptions(AudioTabOptions next) async {
    await _stopPlayback();
    setState(() {
      _options = next;
      _selectedNote = null;
    });
    if (_pcm != null) {
      await _runTranscribe();
    }
  }

  Future<void> _runTranscribe() async {
    final pcm = _pcm;
    if (pcm == null) return;
    final gen = ++_jobGen;
    setState(() {
      _transcribing = true;
      _errorMsg = null;
      _selectedNote = null;
    });

    final opts = _options;
    AudioTabResult result;
    try {
      result = await Isolate.run(() => transcribeAudioToTab(pcm, options: opts));
    } catch (_) {
      result = transcribeAudioToTab(pcm, options: opts);
    }
    if (!mounted || gen != _jobGen) return;

    setState(() {
      _transcribing = false;
      _tab = result;
      _errorMsg = result.notes.isEmpty ? L10n.of(context).audioTabNoNotes : null;
    });
    _clock.update(0.0, const []);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final isAr = L10n.langOf(context) == AppLang.ar;
    final tab = _tab;
    final selectedFallback = (tab != null &&
            _selectedNote != null &&
            _selectedNote! >= 0 &&
            _selectedNote! < tab.notes.length)
        ? [tab.notes[_selectedNote!]]
        : const <AudioTabNote>[];

    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(
          s.audioTabTitle,
          style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 23),
        ),
        actions: [
          if (tab != null && tab.notes.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => _showAscii = !_showAscii),
              child: Text(
                _showAscii ? s.audioTabViewVisual : s.audioTabViewAscii,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kAccent),
              ),
            ),
        ],
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          children: [
            _buildCaptureStrip(s),
            const SizedBox(height: 12),
            Divider(color: kRule, height: 1),
            const SizedBox(height: 10),
            _buildOptionsBar(s, isAr),
            if (_transcribing) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 1.8, color: kAccent),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.audioTabTranscribing,
                    style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12.5, color: kInkSoft),
                  ),
                ],
              ),
            ],
            if (_errorMsg != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMsg!,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12.5, color: kAccent),
              ),
            ],
            if (tab != null && tab.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                s.audioTabStats(tab.notes.length, tab.bpm.round(), tab.barCount),
                style: TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kInkSoft),
              ),
              const SizedBox(height: 8),
              _buildPlaybackBar(s, tab),
              const SizedBox(height: 12),
              if (_showAscii)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(border: Border.all(color: kRule)),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        renderAudioTabAscii(tab),
                        style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 10.5,
                          height: 1.45,
                          color: kInk,
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                // Live fretboard strip showing active fingers in real time
                Container(
                  height: tab.tuning.strings.length <= 4 ? 92 : 118,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    border: Border.all(color: kRule),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _LiveNeckStripPainter(
                          tuning: tab.tuning,
                          clock: _clock,
                          fallbackNotes: selectedFallback,
                          capo: tab.capo,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Interactive scrollable 6-string tab staff
                LayoutBuilder(
                  builder: (ctx, box) {
                    final cw = _AudioTabCanvasPainter.canvasWidth(tab, _pxPerSec, box.maxWidth);
                    final ch = _AudioTabCanvasPainter.canvasHeight(tab.tuning.strings.length);
                    return Container(
                      height: ch,
                      decoration: BoxDecoration(
                        border: Border.all(color: kRule),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SingleChildScrollView(
                          controller: _tabScroll,
                          scrollDirection: Axis.horizontal,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => _onTapTab(d, tab),
                            child: RepaintBoundary(
                              child: CustomPaint(
                                size: Size(cw, ch),
                                painter: _AudioTabCanvasPainter(
                                  tab: tab,
                                  clock: _clock,
                                  pxPerSec: _pxPerSec,
                                  selectedIndex: _selectedNote,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                _buildSelectedNoteBar(s, tab),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
