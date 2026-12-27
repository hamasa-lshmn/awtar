import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:record/record.dart';

import '../audio/chord_synth.dart';
import '../audio/pitch_window.dart';
import '../l10n/strings.dart';
import '../tab/tab.dart' show tunings;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// The tuner: the phone microphone, a real pitch estimate, and open strings for guitar, Drop D,
/// bass, and oud.
class TunerScreen extends StatefulWidget {
  const TunerScreen({super.key, this.debugHz});

  /// Screenshot hook: a tuner that is listening and hearing this pitch, so a still can show the
  /// needle, the note and the string. Only the AWTAR_START builds set it.
  final double? debugHz;
  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen> {
  static const _noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  String _tuningId = 'guitar';

  List<(String, int)> get _strings {
    final t = tunings[_tuningId] ?? tunings['guitar']!;
    // tunings[id].strings are thin-to-thick; reverse so low strings sit left-to-right like E2..E4.
    final midis = t.strings.reversed.toList();
    return [
      for (final m in midis) ('${_noteNames[m % 12]}${m ~/ 12 - 1}', m),
    ];
  }

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _tone = AudioPlayer();
  StreamSubscription<Uint8List>? _sub;

  /// The status line as a function of the strings, so a language change re-words the line that is
  /// already on screen instead of leaving a stale Arabic sentence in an English screen.
  String Function(Strings)? _status;
  String _statusText(Strings s) => (_status ?? (s) => s.tunerPressToStart)(s);
  bool _listening = false;
  bool _denied = false;

  /// The capture is assembled here, not judged chunk by chunk: the recorder hands over whatever
  /// its device buffer holds (on many phones 1792 samples, not 2048), and a per-chunk size test
  /// threw every chunk away, which is a tuner that listens and never hears.
  final CaptureWindow _capture = CaptureWindow();
  int _chunks = 0;

  double? _hz;
  String? _note;
  int _cents = 0;
  int _nearestString = -1;
  double _level = 0;

  @override
  void initState() {
    super.initState();
    final hz = widget.debugHz;
    if (hz != null) {
      _listening = true;
      _status = (s) => s.tunerListening;
      _hz = hz;
      final midi = (69 + 12 * (math.log(hz / 440) / math.ln2)).round();
      _note = '${_noteNames[midi % 12]}${midi ~/ 12 - 1}';
      final exact = 440 * math.pow(2, (midi - 69) / 12);
      _cents = (1200 * (math.log(hz / exact) / math.ln2)).round();
      final strings = _strings;
      var best = -1;
      var bestDiff = 1e9.toDouble();
      for (var i = 0; i < strings.length; i++) {
        final d = (midi - strings[i].$2).abs().toDouble();
        if (d < bestDiff) {
          bestDiff = d;
          best = i;
        }
      }
      _nearestString = best;
      _level = 0.62;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  /// The way back once the microphone has been refused for good.
  Future<void> _openSettings() async {
    try {
      await const MethodChannel('awtar/decode').invokeMethod<bool>('openSettings');
    } catch (_) {
      // no settings route on this platform: the sentence still says where to look
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _recorder.dispose();
    _tone.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_listening) {
      await _stop();
      return;
    }
    try {
      final ok = await _recorder.hasPermission();
      if (!ok) {
        setState(() {
          _denied = true;
          _status = (s) => s.tunerMicNeeded;
        });
        return;
      }
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 44100,
        numChannels: 1,
      ));
      setState(() {
        _listening = true;
        _status = (s) => s.tunerListening;
      });
      _sub = stream.listen(_onAudio, onError: (Object e) {
        setState(() => _status = (s) => s.tunerMicError('$e'));
      });
    } catch (e) {
      setState(() => _status = (s) => s.tunerMicCannotOpen('$e'));
    }
  }

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    await _recorder.stop();
    if (!mounted) return;
    setState(() {
      _listening = false;
      _status = (s) => s.tunerStopped;
      _hz = null;
      _note = null;
      _level = 0;
    });
  }

  void _onAudio(Uint8List chunk) {
    final samples = Int16List.view(chunk.buffer, chunk.offsetInBytes, chunk.length ~/ 2);
    if (samples.isEmpty) return;
    _chunks++;
    final buffer = _capture.add(samples);
    if (buffer == null) {
      // still filling: say how much of a window there is, so a mic that hands over nothing at all
      // does not look like a mic that is working
      if (mounted && _chunks % 8 == 0) {
        setState(() => _status = (s) => s.tunerFilling(_capture.pending, 4096));
      }
      return;
    }

    var sum = 0.0;
    for (final s in buffer) {
      sum += s * s;
    }
    final rms = math.sqrt(sum / buffer.length) / 32768.0;

    final hz = estimatePitch(buffer, 44100);
    if (!mounted) return;
    setState(() {
      _level = rms;
      if (hz == null || rms < 0.004) {
        _hz = null;
        _note = null;
        _status = rms < 0.004 ? (s) => s.tunerNoSound : (s) => s.tunerNoPitch;
        return;
      }
      _hz = hz;
      final midi = 69 + 12 * (math.log(hz / 440.0) / math.ln2);
      final nearest = midi.round();
      _cents = ((midi - nearest) * 100).round();
      const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
      _note = '${names[nearest % 12]}${(nearest ~/ 12) - 1}';
      var best = 0;
      var bestDist = 99;
      for (var i = 0; i < _strings.length; i++) {
        final d = (nearest - _strings[i].$2).abs();
        if (d < bestDist) {
          bestDist = d;
          best = i;
        }
      }
      _nearestString = bestDist <= 2 ? best : -1;
    });
  }

  Future<void> _playTone(int midi) async {
    try {
      await _tone.stop();
      await _tone.play(BytesSource(ChordSynth.note(midi)), volume: 0.7);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final hz = _hz;
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(s.tunerTitle,
            style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              Text(_statusText(s),
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Text(
                      '${s.tunerTuning}: ',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
                    ),
                    const SizedBox(width: 4),
                    for (final t in tunings.values)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _tuningId = t.id;
                            _nearestString = -1;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: _tuningId == t.id ? kAccent : kRule,
                                width: _tuningId == t.id ? 1.5 : 1,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              L10n.langOf(context) == AppLang.ar ? t.nameAr : t.nameEn,
                              style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 10.5,
                                color: _tuningId == t.id ? kAccent : kInk,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _TunerInstrument(
                  note: _note,
                  hz: hz,
                  cents: _cents,
                  active: hz != null,
                  level: _level,
                ),
              ),
              const SizedBox(height: 10),
              // the open strings of the selected tuning: tap to hear the reference
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _strings.length; i++)
                    GestureDetector(
                      onTap: () => _playTone(_strings[i].$2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: _nearestString == i ? kAccent : kRule,
                            width: _nearestString == i ? 1.6 : 1,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(_strings[i].$1,
                            style: TextStyle(
                              fontFamily: 'TabMono',
                              fontSize: 12,
                              color: _nearestString == i ? kAccent : kInk,
                            )),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _start,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kInk,
                        side: BorderSide(color: _denied ? kAccent : kInk, width: 1.2),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                      ),
                      child: Text(_listening ? s.tunerStop : s.tunerStart,
                          style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14)),
                    ),
                  ),
                ],
              ),
              if (_denied) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _openSettings,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kAccent,
                    side: BorderSide(color: kAccent, width: 1.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                  ),
                  child: Text(s.tunerOpenSettings,
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 13)),
                ),
              ],
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// One instrument, not three floating pieces: the ruler is the spine. The level bar runs along its
/// top, the note and the cents sit on the ruler, and the needle is attached to it.
class _TunerInstrument extends StatelessWidget {
  const _TunerInstrument({
    required this.note,
    required this.hz,
    required this.cents,
    required this.active,
    required this.level,
  });

  final String? note;
  final double? hz;
  final int cents;
  final bool active;
  final double level;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: CustomPaint(
        painter: _InstrumentPainter(
            note: note,
            hz: hz,
            cents: cents,
            active: active,
            level: level,
            reading: hz == null ? '' : L10n.of(context).tunerCents(hz!, cents)),
      ),
    );
  }
}

class _InstrumentPainter extends CustomPainter {
  _InstrumentPainter({
    required this.note,
    required this.hz,
    required this.cents,
    required this.active,
    required this.level,
    required this.reading,
  });

  /// "‑12 cents · 110.0 Hz" in the language on screen: a painter has no BuildContext to read it
  /// from, so the widget hands it over.
  final String reading;

  final String? note;
  final double? hz;
  final int cents;
  final bool active;
  final double level;

  void _text(Canvas canvas, String value, TextStyle style, Offset center) {
    final tp = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final rulerY = size.height * 0.66;
    final half = size.width * 0.40;

    const levelTop = 8.0;
    canvas.drawLine(
      const Offset(0, levelTop),
      Offset(size.width, levelTop),
      Paint()
        ..strokeWidth = 3
        ..color = kRule.withValues(alpha: 0.45),
    );
    if (active) {
      canvas.drawLine(
        const Offset(0, levelTop),
        Offset(size.width * level.clamp(0.0, 1.0), levelTop),
        Paint()
          ..strokeWidth = 3
          ..color = kInk.withValues(alpha: 0.75),
      );
    }

    final tick = Paint()
      ..strokeWidth = 1.1
      ..color = kRule;
    canvas.drawLine(Offset(cx - half, rulerY), Offset(cx + half, rulerY), tick);
    for (var i = -5; i <= 5; i++) {
      final x = cx + (i / 5) * half;
      canvas.drawLine(Offset(x, rulerY), Offset(x, rulerY - (i == 0 ? 18 : 10)), tick);
    }
    _text(canvas, '-50', TextStyle(fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        Offset(cx - half, rulerY + 12));
    _text(canvas, '0', TextStyle(fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        Offset(cx, rulerY + 12));
    _text(canvas, '+50', TextStyle(fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        Offset(cx + half, rulerY + 12));

    _text(
      canvas,
      note ?? '',
      TextStyle(
        fontFamily: 'Amiri',
        fontWeight: FontWeight.w700,
        fontSize: active ? 78 : 40,
        color: active ? kInk : kInkSoft.withValues(alpha: 0.4),
      ),
      Offset(cx, rulerY - 74),
    );

    if (active) {
      final clamped = cents.clamp(-50, 50) / 50.0;
      final x = cx + clamped * half;
      final inTune = cents.abs() <= 5;
      canvas.drawLine(
        Offset(x, rulerY - 24),
        Offset(x, rulerY + 6),
        Paint()
          ..strokeWidth = 2.0
          ..color = (inTune ? kInk : kAccent).withValues(alpha: 0.9),
      );
      _text(
        canvas,
        reading,
        TextStyle(fontFamily: 'TabMono', fontSize: 12, color: kInkSoft),
        Offset(cx, rulerY + 34),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _InstrumentPainter old) =>
      old.note != note ||
      old.hz != hz ||
      old.cents != cents ||
      old.active != active ||
      old.level != level ||
      old.reading != reading;
}
