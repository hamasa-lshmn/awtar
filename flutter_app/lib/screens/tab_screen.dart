import 'dart:io';

import 'package:flutter/material.dart';

import '../analysis/platform_audio.dart';
import '../tab/score_container.dart';
import '../tab/score_parser.dart';
import '../tab/tab.dart' as tablib;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Tab from a score: pick a MusicXML or MIDI file, choose the instrument, read the tab.
///
/// The tab is set in the notebook's own type: a mono face on paper, bars as columns, numbers on
/// their lines, the same plain-text export the band reads.
class TabScreen extends StatefulWidget {
  const TabScreen({super.key});
  @override
  State<TabScreen> createState() => _TabScreenState();
}

class _TabScreenState extends State<TabScreen> {
  String _tuningId = 'guitar';
  String? _fileName;
  String? _error;
  ParsedScore? _score;
  tablib.Tab? _tab;
  bool _busy = false;

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await PlatformAudio.pickFile();
      if (picked == null) {
        setState(() => _busy = false);
        return;
      }
      final bytes = await File(picked.path).readAsBytes();
      final score = parseAnything(bytes: bytes, fileName: picked.name);
      if (!mounted) return;
      setState(() {
        _fileName = picked.name;
        _score = score;
        _tab = tablib.buildTab(score.notes, _tuningId, bpm: score.bpm);
        _busy = false;
      });
    } on ParseException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.messageAr;
          _score = null;
          _tab = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'حصل خطأ وأنا بقرا الملف. جرّب ملف تاني.';
          _score = null;
          _tab = null;
        });
      }
    }
  }

  void _setTuning(String id) {
    setState(() {
      _tuningId = id;
      final score = _score;
      if (score != null) _tab = tablib.buildTab(score.notes, id, bpm: score.bpm);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tablib.Tab? tab = _tab;
    final score = _score;
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: const Text('تاب من نوتة', style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          children: [
            if (_fileName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(_fileName!, style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
              ),
            Text(
              _error ?? (score == null ? scoreHint : '${score.partName} · ${score.notes.length} نوتة'),
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: _error == null ? kInkSoft : kAccent),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _pick,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kInk, width: 1.2),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(_busy ? 'بقرا…' : 'اختار ملف النوتة',
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14)),
            ),
            const SizedBox(height: 14),
            // instrument / tuning
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tablib.tunings.values)
                  GestureDetector(
                    onTap: () => _setTuning(t.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        border: Border.all(color: _tuningId == t.id ? kAccent : kRule, width: _tuningId == t.id ? 1.6 : 1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(t.nameAr,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11,
                              color: _tuningId == t.id ? kAccent : kInk)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (tab != null) ...[
              Text('${tab.bars} بار · ${tab.noteCount} نوتة${tab.unplaced.isEmpty ? "" : " · ${tab.unplaced.length} نوتة خارج المدى"}',
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(border: Border.all(color: kRule)),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    tablib.renderTabText(tab),
                    style: const TextStyle(fontFamily: 'TabMono', fontSize: 10, height: 1.45, color: kInk),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text('التاب نص عادي بنفس صيغة الفرقة: e B G D A E، الأرقام على الخطوط، ~ للنغمة الممسوكة، | بين البارات.',
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}
