import 'package:flutter/material.dart';

import '../app_info.dart';
import 'song_screen.dart' show kInk, kInkSoft, kPaper, kRule;

/// Which build he is holding: the one screen that answers "what am I running" without a round trip.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: const Text('عن أوتار',
            style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 20)),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 30),
          children: [
            _Row(label: 'الإصدار', value: AppInfo.version),
            _Row(label: 'الكوميت', value: AppInfo.shortCommit, mono: true),
            _Row(label: 'وقت البناء', value: AppInfo.builtLabel, mono: true),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: kRule)),
              child: Text(
                'لو حصلت مشكلة، ابعت السطر ده زي ما هو:\nأوتار ${AppInfo.line}',
                style: const TextStyle(
                    fontFamily: 'PlexArabic', fontSize: 11, color: kInk, height: 1.6),
              ),
            ),
            const SizedBox(height: 16),
            const Text('كل حاجة بتتحسب على الموبايل. مفيش حساب ولا إنترنت.',
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(label,
                style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    fontFamily: mono ? 'TabMono' : 'PlexArabic', fontSize: 12.5, color: kInk)),
          ),
        ],
      ),
    );
  }
}
