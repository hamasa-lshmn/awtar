import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../analysis/pipeline.dart';
import '../analysis/platform_audio.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Analyse a file from the phone.
///
/// The decode and the analysis both run off the UI thread: the file is read and decoded in an
/// isolate, the pipeline runs in another isolate, and the screen only receives the result. The
/// elapsed time shown is measured on the device that ran it.
class AnalyseScreen extends StatefulWidget {
  const AnalyseScreen({super.key});
  @override
  State<AnalyseScreen> createState() => _AnalyseScreenState();
}

class _AnalyseScreenState extends State<AnalyseScreen> {
  String _status = 'اختار ملف صوتي من الموبايل';
  bool _busy = false;
  double _progress = 0;
  String? _fileName;
  AnalysisResult? _result;
  double? _elapsed;
  String? _formatNote;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _progress = 0.05;
      _result = null;
      _elapsed = null;
      _formatNote = null;
      _status = 'بفتح الملف…';
    });
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.audio, withData: false);
      final path = picked?.files.single.path;
      if (path == null) {
        setState(() {
          _busy = false;
          _status = 'مفيش ملف مختار';
        });
        return;
      }
      _fileName = picked!.files.single.name;
      setState(() {
        _status = 'بقرا الملف…';
        _progress = 0.15;
      });

      final lower = path.toLowerCase();
      String? formatLabel;
      Float64List? pcm;
      if (lower.endsWith('.wav')) {
        final bytes = await File(path).readAsBytes();
        pcm = decodeWav(bytes);
        formatLabel = 'WAV';
        if (pcm == null) {
          setState(() {
            _busy = false;
            _status = 'الملف مش WAV صالح (محتاج 16-bit PCM)';
          });
          return;
        }
      } else {
        setState(() {
          _status = 'بفك الترميز بفك الترميز بتاع أندرويد…';
          _progress = 0.3;
        });
        final info = await PlatformAudio.describe(path);
        formatLabel = (info['mime'] as String?) ?? lower.split('.').last;
        final decoded = await PlatformAudio.decodePcm(path);
        pcm = Float64List.fromList(decoded);
        if (pcm.isEmpty) {
          setState(() {
            _busy = false;
            _status = 'الجهاز مش قادر يفك ترميز الملف ده ($formatLabel)';
          });
          return;
        }
      }

      setState(() {
        _status = 'بحلل…';
        _progress = 0.55;
      });
      final samples = pcm;
      final stopwatch = Stopwatch()..start();
      final result = await Isolate.run(() => Analyzer().analyse(samples));
      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 1;
        _result = result;
        _elapsed = stopwatch.elapsedMilliseconds / 1000;
        _status = 'خلص';
        _formatNote = '$formatLabel · ${result.duration.toStringAsFixed(1)} ثانية · اتحسب على الجهاز';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'حصل خطأ: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: const Text('حلّل ملف', style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: ListView(
            children: [
              const SizedBox(height: 4),
              Text(_fileName ?? _status,
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
              const SizedBox(height: 10),
              if (_busy) LinearProgressIndicator(value: _progress, color: kInk, backgroundColor: kRule),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _busy ? null : _pick,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  side: const BorderSide(color: kInk, width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                ),
                child: const Text('اختار ملف صوتي', style: TextStyle(fontFamily: 'PlexArabic', fontSize: 14)),
              ),
              const SizedBox(height: 20),
              if (r != null) ...[
                _Row(label: 'السرعة', value: '${r.bpm.toStringAsFixed(1)} نبضة'),
                _Row(label: 'المقام', value: r.keyName),
                _Row(label: 'عدد البارات', value: '${r.bars.length}'),
                _Row(label: 'الوقت', value: '${_elapsed?.toStringAsFixed(2)} ثانية'),
                if (_formatNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 12),
                    child: Text(_formatNote!,
                        style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
                  ),
                const Divider(color: kRule, height: 26),
                for (final b in r.bars)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 34,
                          child: Text('${b.index}',
                              style: const TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                        ),
                        SizedBox(
                          width: 64,
                          child: Text(b.chord,
                              style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 20, color: kInk)),
                        ),
                        Expanded(
                          child: Container(
                            height: 3,
                            color: b.confidence > 0.6 ? kInk : (b.confidence > 0.4 ? kInkSoft : kAccent),
                          ),
                        ),
                        SizedBox(
                          width: 44,
                          child: Text('${(b.confidence * 100).round()}%',
                              textAlign: TextAlign.left,
                              style: const TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                const Text('الأكوردات مقروءة من التسجيل — الثقة جنب كل بار، مش مخفية.',
                    style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
                const SizedBox(height: 24),
              ],
            ],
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
          Text(label, style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
          const Spacer(),
          Text(value, style: const TextStyle(fontFamily: 'TabMono', fontSize: 13, color: kInk)),
        ],
      ),
    );
  }
}
