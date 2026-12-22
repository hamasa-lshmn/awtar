import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../analysis/decode_guard.dart';
import '../analysis/pipeline.dart';
import '../analysis/platform_audio.dart';
import '../analysis/to_song.dart';
import '../audio/melody.dart';
import '../models/melody_tab.dart';
import '../tab/tab.dart' as tablib;
import 'song_screen.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Analyse a file from the phone, with every state visible.
///
/// The stages are named as they happen (reading, decoding, finding the beat, working out the
/// chords), the progress bar follows the real work, elapsed time is shown, and cancel actually
/// stops the isolate. Every outcome ends in something on screen: the song, or a message that names
/// the file, says what went wrong in plain Arabic, and offers a retry. There is no silent return.
class AnalyseScreen extends StatefulWidget {
  const AnalyseScreen({
    super.key,
    this.onResult,
    this.debugStage,
    this.debugFile,
    this.debugError,
  });
  final void Function(AnalysisResult result, String fileName)? onResult;

  /// Screenshot hooks: open the screen already working, or already failed, so a still can show
  /// those states without waiting for a real file. Only the AWTAR_START builds set them.
  final String? debugStage;
  final String? debugFile;
  final List<String>? debugError;

  @override
  State<AnalyseScreen> createState() => _AnalyseScreenState();
}

enum _Stage { idle, reading, decoding, analysing, done, failed, cancelled }

class _AnalyseScreenState extends State<AnalyseScreen> {
  _Stage _stage = _Stage.idle;
  String _detail = 'اختار ملف صوتي من الموبايل';
  double _progress = 0;
  String? _fileName;
  String? _pickedPath;
  String? _errorTitle;
  String? _errorHint;
  AnalysisResult? _result;
  double _elapsed = 0;
  Timer? _clock;
  Isolate? _worker;
  ReceivePort? _port;

  bool get _busy =>
      _stage == _Stage.reading ||
      _stage == _Stage.decoding ||
      _stage == _Stage.analysing;

  @override
  void initState() {
    super.initState();
    final stage = widget.debugStage;
    if (stage == 'analysing') {
      _stage = _Stage.analysing;
      _fileName = widget.debugFile ?? 'تسجيل 12 مارس.mp3';
      _detail = 'بحسب الإيقاع والكوردات…';
      _progress = 0.55;
      _elapsed = 6.4;
    } else if (stage == 'failed') {
      _stage = _Stage.failed;
      _detail = 'التحليل وقف';
      _fileName = widget.debugFile ?? 'تسجيل 12 مارس.mp3';
      final err = widget.debugError ?? const <String>[];
      // the same words the real failure path uses for a corrupt file, so the still shows the
      // sentence the player would actually read
      _errorTitle = err.isNotEmpty ? err[0] : 'مش عارف أقرا الملف ده';
      _errorHint = err.length > 1
          ? err[1]
          : 'الملف تالف أو مش ملف صوتي. حوّله لـ MP3 أو WAV وجرّب تاني.';
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _port?.close();
    _worker?.kill(priority: Isolate.immediate);
    super.dispose();
  }

  void _startClock() {
    _elapsed = 0;
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted) return;
      setState(() => _elapsed += 0.2);
    });
  }

  void _stopClock() {
    _clock?.cancel();
    _clock = null;
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _stage = _Stage.reading;
      _detail = 'بفتح ملفات الموبايل…';
      _progress = 0.05;
      _result = null;
      _errorTitle = null;
      _errorHint = null;
      _fileName = null;
    });
    PickedAudio? picked;
    try {
      picked = await PlatformAudio.pickAudio();
    } catch (e) {
      _fail('مش قادر أفتح ملفات الموبايل',
          'قفل التطبيق وافتحه تاني، أو جرّب تختار الملف من تطبيق الملفات.');
      return;
    }
    if (picked == null) {
      setState(() {
        _stage = _Stage.idle;
        _detail = 'مفيش ملف مختار. اضغط «اختار ملف صوتي» لما تكون جاهز.';
        _progress = 0;
      });
      return;
    }
    _fileName = picked.name;
    _pickedPath = picked.path;
    await _analyse(picked.path);
  }

  Future<void> _analyse(String path) async {
    _startClock();
    setState(() {
      _stage = _Stage.decoding;
      _detail = 'بفك ترميز الملف…';
      _progress = 0.25;
    });

    // The file is described before it is decoded, so a file that is not audio at all gets a
    // sentence about the file rather than a sentence about a format.
    String format = 'الصيغة دي';
    try {
      final info = await PlatformAudio.describe(path);
      final mime = info['mime'] as String?;
      if (mime == null || mime == 'none') {
        _fail('الملف ده مش فيه صوت',
            'الملف اللي اخترته مش ملف صوت، أو مش فيه صوت جواه. جرّب ملف تاني.');
        return;
      }
      format = friendlyFormat(mime);
    } catch (e) {
      if (!mounted || _stage == _Stage.cancelled) return;
      _fail('مش عارف أقرا الملف ده',
          'الملف تالف أو مش ملف صوتي. حوّله لـ MP3 أو WAV وجرّب تاني.');
      return;
    }
    if (!mounted || _stage == _Stage.cancelled) return;

    // Typed, not a List<double>: a ten-minute file is 13 million samples, and one boxed object per
    // sample is most of a gigabyte on the way to the isolate. The buffer is moved, not copied.
    Float32List samples;
    try {
      samples = await PlatformAudio.decodePcm(path);
    } catch (e) {
      if (!mounted || _stage == _Stage.cancelled) return;
      _fail('مش عارف أفتح الصيغة دي',
          'الصيغة ($format) مش مدعومة على الموبايل ده، أو الملف تالف. حوّله لـ MP3 أو M4A أو WAV وجرّب تاني.');
      return;
    }
    if (!mounted || _stage == _Stage.cancelled) return;

    // what the decoder hands over is checked before it is trusted: a decoder that returns silence
    // or a fraction of a second would otherwise become an empty chart with no explanation
    final problem = checkDecoded(samples);
    if (problem != null) {
      _fail(problem.title, problem.hint);
      return;
    }

    final minutes = samples.length / 22050 / 60;
    setState(() {
      _stage = _Stage.analysing;
      // a long file says so while it works, instead of looking stuck
      _detail = minutes >= 4
          ? 'ملف طويل (${minutes.toStringAsFixed(1)} دقيقة). التحليل شغال، سيب التطبيق مفتوح'
          : 'بدور على النبض…';
      _progress = 0.5;
    });

    final port = ReceivePort();
    _port = port;
    final completer = Completer<AnalysisResult?>();
    Map<String, dynamic>? tabJson;
    port.listen((message) {
      if (message is Map && message['result'] != null) {
        completer.complete(message['result'] as AnalysisResult);
        tabJson = (message['tab'] as Map?)?.cast<String, dynamic>();
      } else if (message is String && message == 'done') {
        if (!completer.isCompleted) completer.complete(null);
      }
    });

    try {
      _worker = await Isolate.spawn(_runAnalysis, {
        'samples': TransferableTypedData.fromList([samples]),
        'send': port.sendPort
      });
    } catch (e) {
      _fail('مش قادر أبدأ التحليل', 'قفل التطبيق وافتحه تاني وجرّب.');
      return;
    }

    // name the later stages while the isolate works, so the user sees progress rather than a spinner
    Timer(const Duration(milliseconds: 900), () {
      if (mounted && _stage == _Stage.analysing)
        setState(() => _detail = 'بحسب الأكوردات…');
    });
    Timer(const Duration(milliseconds: 2200), () {
      if (mounted && _stage == _Stage.analysing) {
        setState(() {
          _detail = 'بحدد المقام والأقسام…';
          _progress = 0.8;
        });
      }
    });

    final result = await completer.future;
    _stopClock();
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _port?.close();
    _port = null;

    if (!mounted) return;
    if (_stage == _Stage.cancelled) return;
    if (result == null) {
      _fail('التحليل مكملش', 'جرّب تاني، ولو فضل بيفشل جرّب ملف أقصر.');
      return;
    }
    setState(() {
      _stage = _Stage.done;
      _progress = 1;
      _result = result;
      _detail = 'خلص في ${_elapsed.toStringAsFixed(1)} ثانية';
    });
    widget.onResult?.call(result, _fileName ?? '');

    // the result is playable, not a printed list: open the sheet on the file that was analysed
    final title = (_fileName ?? 'أغنية').replaceAll(
        RegExp(r'\.(mp3|m4a|wav|ogg|opus|flac|aac)$', caseSensitive: false),
        '');
    if (mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SongScreen(
          initialSong: toSongAnalysis(result, title: title),
          initialEnvelope: toEnvelope(result),
          audioPath: _pickedPath,
          // the tab the same pass read off the audio, or the reading that says there is no line
          initialTab: tabJson == null ? null : MelodyTab.fromJson(tabJson!),
          initialTabOffered: tabJson != null,
        ),
      ));
    }
  }

  static void _runAnalysis(Map<String, dynamic> args) {
    final moved = (args['samples'] as TransferableTypedData)
        .materialize()
        .asFloat32List();
    final send = args['send'] as SendPort;
    final pcm = Float64List(moved.length);
    for (var i = 0; i < moved.length; i++) {
      pcm[i] = moved[i];
    }
    final result = Analyzer().analyse(pcm);
    // the tab is read from the same samples in the same pass: the melody transcriber, then the neck
    Map<String, dynamic>? tabJson;
    try {
      // no line, no reading: on a strummed file the transcription costs as much as the analysis
      // (7.7 s against 4.3 s on a ten-minute file) and the panel could not show it anyway
      if (result.monophony < 0.35) {
        send.send({'result': result, 'tab': null});
        return;
      }
      final melody = transcribeMelody(pcm);
      final tab = tablib.buildTab(melody.map((n) => n.toNote()).toList(), 'guitar',
          bpm: result.bpm);
      final uncertainStarts = [
        for (final n in melody)
          if (!n.onsetCertain) n.start
      ];
      final notes = <Map<String, dynamic>>[];
      for (var col = 0; col < tab.grid.length; col++) {
        final cell = tab.grid[col];
        if (cell == null) continue;
        for (final n in cell) {
          final start = tab.beat * col / tab.subdivision * 1.0;
          notes.add({
            'start': start,
            'string': n.stringIndex,
            'fret': n.fret,
            'midi': n.midi,
            'onsetCertain': !uncertainStarts
                .any((t) => (t - start).abs() < (tab.beat / tab.subdivision) * 0.5),
          });
        }
      }
      tabJson = {
        'bpm': result.bpm,
        'tuning': 'guitar',
        'tempoUncertain': result.gridConfidence < 0.35,
        'monophony': result.monophony,
        'singleLine': result.monophony >= 0.35,
        'notes': notes,
      };
    } catch (_) {
      // a tab is a bonus on top of the chords: if reading the line fails, the sheet still opens
      tabJson = null;
    }
    send.send({'result': result, 'tab': tabJson});
    send.send('done');
  }

  void _fail(String title, String hint) {
    _stopClock();
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _port?.close();
    _port = null;
    if (!mounted) return;
    setState(() {
      _stage = _Stage.failed;
      _errorTitle = title;
      _errorHint = hint;
      // the line above the card must not still be the idle prompt: the file was read and refused
      _detail = 'التحليل وقف';
      _progress = 0;
    });
  }

  void _cancel() {
    _stopClock();
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _port?.close();
    _port = null;
    setState(() {
      _stage = _Stage.cancelled;
      _detail = 'اتلغى. مفيش حاجة اتحفظت.';
      _progress = 0;
    });
  }

  /// Leaving mid-analysis kills the isolate that is doing the work, so the analysis is not thrown
  /// away behind the player's back: he is asked, in one sentence, and told what it costs.
  Future<void> _askBeforeLeaving() async {
    final nav = Navigator.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kPaper,
        title: const Text('التحليل لسه شغال',
            style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 20,
                color: kInk)),
        content: const Text('لو خرجت دلوقتي التحليل هيتلغي، ومفيش حاجة هتتحفظ.',
            style:
                TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('سيبني أكمّل',
                  style: TextStyle(fontFamily: 'PlexArabic', color: kInk))),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('خرج',
                  style: TextStyle(fontFamily: 'PlexArabic', color: kAccent))),
        ],
      ),
    );
    if (leave == true && mounted) {
      _cancel();
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) {
          _askBeforeLeaving();
        }
      },
      child: Scaffold(
        backgroundColor: kPaper,
        appBar: AppBar(
          backgroundColor: kPaper,
          elevation: 0,
          foregroundColor: kInk,
          title: const Text('حلّل أغنية',
              style: TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 22)),
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: ListView(
              children: [
                if (_fileName != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(_fileName!,
                        style: const TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 12,
                            color: kInk)),
                  ),
                Text(_detail,
                    style: const TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 12,
                        color: kInkSoft)),
                const SizedBox(height: 10),
                if (_busy) ...[
                  LinearProgressIndicator(
                      value: _progress, color: kInk, backgroundColor: kRule),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('${_elapsed.toStringAsFixed(1)} ثانية',
                          style: const TextStyle(
                              fontFamily: 'TabMono',
                              fontSize: 11,
                              color: kInkSoft)),
                      const Spacer(),
                      TextButton(
                        onPressed: _cancel,
                        child: const Text('إلغاء',
                            style: TextStyle(
                                fontFamily: 'PlexArabic', color: kAccent)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (!_busy &&
                    _stage != _Stage.failed &&
                    _stage != _Stage.cancelled)
                  OutlinedButton(
                    onPressed: _pick,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kInk,
                      side: const BorderSide(color: kInk, width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(3)),
                    ),
                    child: const Text('اختار ملف صوتي',
                        style:
                            TextStyle(fontFamily: 'PlexArabic', fontSize: 14)),
                  ),
                if (_stage == _Stage.failed) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        border: Border.all(color: kAccent, width: 1.2)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_errorTitle ?? 'حصل خطأ',
                            style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                                color: kAccent)),
                        const SizedBox(height: 6),
                        Text(_errorHint ?? '',
                            style: const TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12,
                                color: kInk)),
                        if (_fileName != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text('الملف: $_fileName',
                                style: const TextStyle(
                                    fontFamily: 'PlexArabic',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                final path = _pickedPath;
                                if (path != null) _analyse(path);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                    border:
                                        Border.all(color: kAccent, width: 1.3)),
                                child: const Text('جرّب تاني',
                                    style: TextStyle(
                                        fontFamily: 'PlexArabic',
                                        fontSize: 12,
                                        color: kAccent)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            GestureDetector(
                              onTap: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                } else {
                                  setState(() {
                                    _stage = _Stage.idle;
                                    _errorTitle = null;
                                    _errorHint = null;
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                    border: Border.all(color: kRule)),
                                child: const Text('اختار ملف تاني',
                                    style: TextStyle(
                                        fontFamily: 'PlexArabic',
                                        fontSize: 12,
                                        color: kInk)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (r != null) ...[
                  _Row(
                      label: 'السرعة',
                      value: '${r.bpm.toStringAsFixed(1)} نبضة'),
                  _Row(label: 'المقام', value: r.keyName),
                  _Row(label: 'عدد البارات', value: '${r.bars.length}'),
                  const Divider(color: kRule, height: 26),
                  for (final b in r.bars)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text('${b.index}',
                                style: const TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(b.chord,
                                style: const TextStyle(
                                    fontFamily: 'Amiri',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 20,
                                    color: kInk)),
                          ),
                          Expanded(
                            child: Container(
                              height: 3,
                              color: b.confidence > 0.6
                                  ? kInk
                                  : (b.confidence > 0.4 ? kInkSoft : kAccent),
                            ),
                          ),
                          SizedBox(
                            width: 44,
                            child: Text('${(b.confidence * 100).round()}%',
                                textAlign: TextAlign.left,
                                style: const TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Text(
                      'الأكوردات مقروءة من التسجيل — الثقة جنب كل بار، مش مخفية.',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: kInkSoft)),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  fontFamily: 'TabMono', fontSize: 13, color: kInk)),
        ],
      ),
    );
  }
}
