import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// The maqam reference: the sixteen maqamat with their Arabic names and their degrees in cents.
/// Data is the same reference the web prototype shipped (maqamworld.com), bundled as an asset.
class MaqamatScreen extends StatefulWidget {
  const MaqamatScreen({super.key});
  @override
  State<MaqamatScreen> createState() => _MaqamatScreenState();
}

class _MaqamatScreenState extends State<MaqamatScreen> {
  List<Map<String, dynamic>>? _maqamat;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _maqamat = list);
    } catch (e) {
      if (mounted) setState(() => _error = 'مش قادر أقرا بيانات المقامات: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: const Text('المقامات', style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: _error != null
            ? Center(child: Text(_error!, style: const TextStyle(fontFamily: 'PlexArabic', color: kInkSoft)))
            : _maqamat == null
                ? const Center(child: CircularProgressIndicator(color: kInk))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                    itemCount: _maqamat!.length,
                    separatorBuilder: (_, __) => const Divider(color: kRule, height: 1),
                    itemBuilder: (context, i) {
                      final m = _maqamat![i];
                      final degrees = (m['degrees'] as List).cast<Map<String, dynamic>>();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m['ar'] as String,
                                      style: const TextStyle(
                                          fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22, color: kInk)),
                                  Text(m['en'] as String,
                                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                                ],
                              ),
                            ),
                            Text(
                              degrees.map((d) => '${d['note']}').join(' · '),
                              style: const TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kInkSoft),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
