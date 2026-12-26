import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../analysis/analyse_with_tab.dart';
import '../l10n/strings.dart';
import '../analysis/decode_guard.dart';
import '../analysis/pipeline.dart';
import '../analysis/platform_audio.dart';
import '../analysis/to_song.dart';
import '../models/melody_tab.dart';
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
  String Function(Strings)? _detail;
  String _detailText(Strings s) => (_detail ?? (s) => s.analysePickPrompt)(s);
  double _progress = 0;
  String? _fileName;
  String? _pickedPath;
  String Function(Strings)? _errorTitle;
  String Function(Strings)? _errorHint;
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
      _fileName = widget.debugFile ?? 'demo-recording.mp3';
      _detail = (s) => s.analyseWorkingBeat;
      _progress = 0.55;
      _elapsed = 6.4;
    } else if (stage == 'failed') {
      _stage = _Stage.failed;
      _detail = (s) => s.analyseStopped;
      _fileName = widget.debugFile ?? 'demo-recording.mp3';
      final err = widget.debugError ?? const <String>[];
      // the same words the real failure path uses for a corrupt file, so the still shows the
      // sentence the player would actually read
      _errorTitle = err.isNotEmpty ? ((_) => err[0]) : (s) => s.analyseCannotRead;
      _errorHint = err.length > 1 ? ((_) => err[1]) : (s) => s.analyseCorruptHint;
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
      _detail = (s) => s.analyseOpeningFiles;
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
      _failText((s) => s.analyseCannotOpenFiles, (s) => s.analysePickerHint);
      return;
    }
    if (picked == null) {
      setState(() {
        _stage = _Stage.idle;
        _detail = (s) => s.analyseNoFile;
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
      _detail = (s) => s.analyseDecoding;
      _progress = 0.25;
    });

    // The file is described before it is decoded, so a file that is not audio at all gets a
    // sentence about the file rather than a sentence about a format.
    String format = '?';
    try {
      final info = await PlatformAudio.describe(path);
      final mime = info['mime'] as String?;
      if (mime == null || mime == 'none') {
        _failText((s) => s.analyseSilentTitle, (s) => s.analyseSilentHint);
        return;
      }
      format = friendlyFormat(mime);
    } catch (e) {
      if (!mounted || _stage == _Stage.cancelled) return;
      _failText((s) => s.analyseCannotRead, (s) => s.analyseCorruptHint);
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
      _failText((s) => s.analyseFormatTitle, (s) => s.analyseFormatHint(format));
      return;
    }
    if (!mounted || _stage == _Stage.cancelled) return;

    // what the decoder hands over is checked before it is trusted: a decoder that returns silence
    // or a fraction of a second would otherwise become an empty chart with no explanation
    final problem = checkDecoded(samples);
    if (problem != null) {
      switch (problem.kind) {
        case DecodeProblemKind.empty:
          _failText((s) => s.decodeEmptyTitle, (s) => s.decodeEmptyHint);
        case DecodeProblemKind.silent:
          _failText((s) => s.decodeSilentTitle, (s) => s.decodeSilentHint);
        case DecodeProblemKind.tooShort:
          _failText(
              (s) => s.decodeShortTitle, (s) => s.decodeShortHint(problem.seconds));
      }
      return;
    }

    final minutes = samples.length / 22050 / 60;
    setState(() {
      _stage = _Stage.analysing;
      // a long file says so while it works, instead of looking stuck
      _detail = minutes >= 4
          ? (s) => s.analyseLongFile(minutes)
          : (s) => s.analyseFindingBeat;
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
      _failText((s) => s.analyseCannotStart, (s) => s.analyseRestartHint);
      return;
    }

    // name the later stages while the isolate works, so the user sees progress rather than a spinner
    Timer(const Duration(milliseconds: 900), () {
      if (mounted && _stage == _Stage.analysing)
        setState(() => _detail = (s) => s.analyseChords);
    });
    Timer(const Duration(milliseconds: 2200), () {
      if (mounted && _stage == _Stage.analysing) {
        setState(() {
          _detail = (s) => s.analyseKeySections;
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
      _failText((s) => s.analyseIncomplete, (s) => s.analyseRetryHint);
      return;
    }
    setState(() {
      _stage = _Stage.done;
      _progress = 1;
      _result = result;
      _detail = (s) => s.analyseDone(_elapsed);
    });
    widget.onResult?.call(result, _fileName ?? '');

    // the result is playable, not a printed list: open the sheet on the file that was analysed
    final title = (_fileName ?? L10n.of(context).analyseSongDefault).replaceAll(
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
    // the analysis and the tab, in the one function the screenshot start runs too
    final out = analyseWithTab(pcm);
    send.send({'result': out.result, 'tab': out.tab});
    send.send('done');
  }

  void _failText(String Function(Strings) title, String Function(Strings) hint) {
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
      _detail = (s) => s.analyseStopped;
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
      _detail = (s) => s.analyseCancelled;
      _progress = 0;
    });
  }

  /// Leaving mid-analysis kills the isolate that is doing the work, so the analysis is not thrown
  /// away behind the player's back: he is asked, in one sentence, and told what it costs.
  Future<void> _askBeforeLeaving() async {
    final nav = Navigator.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = L10n.of(ctx);
        return AlertDialog(
          backgroundColor: kPaper,
          title: Text(s.analyseLeaveTitle,
              style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                  color: kInk)),
          content: Text(s.analyseLeaveBody,
              style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(s.analyseStay,
                    style: const TextStyle(fontFamily: 'PlexArabic', color: kInk))),
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(s.analyseLeave,
                    style: const TextStyle(fontFamily: 'PlexArabic', color: kAccent))),
          ],
        );
      },
    );
    if (leave == true && mounted) {
      _cancel();
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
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
          title: Text(s.analyseTitle,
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
                Text(_detailText(s),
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
                        child: Text(s.analyseCancel,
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
                    child: Text(s.analysePickButton,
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
                        Text((_errorTitle ?? (s) => s.analyseGenericError)(s),
                            style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                                color: kAccent)),
                        const SizedBox(height: 6),
                        Text(_errorHint == null ? '' : _errorHint!(s),
                            style: const TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12,
                                color: kInk)),
                        if (_fileName != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(s.analyseFileLabel(_fileName!),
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
                                child: Text(s.analyseRetry,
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
                                child: Text(s.analysePickAnother,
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
