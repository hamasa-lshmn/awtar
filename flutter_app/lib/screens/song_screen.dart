import 'package:flutter/material.dart';

import '../models/song_analysis.dart';

/// Song screen — first pass.
///
/// This renders the precomputed analysis of the bundled demo clip so the data path is real
/// end to end (asset -> model -> UI) before any animation is attached. The nine animations
/// are the next step and are NOT here yet.
class SongScreen extends StatefulWidget {
  const SongScreen({super.key});

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> {
  SongAnalysis? _song;
  Object? _error;

  @override
  void initState() {
    super.initState();
    SongAnalysis.loadAsset('assets/demo/analysis.json')
        .then((s) => setState(() => _song = s))
        .catchError((Object e) => setState(() => _error = e));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF10140F),
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: _error != null
              ? Center(child: Text('مش قادر أحمّل التحليل: $_error'))
              : _song == null
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFE2A33C)))
                  : _Body(song: _song!),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.song});
  final SongAnalysis song;

  @override
  Widget build(BuildContext context) {
    const textHigh = Color(0xFFF2EDE3);
    const textMid = Color(0xFFA9A79B);
    const brass = Color(0xFFE2A33C);
    const surface = Color(0xFF171C15);
    const raised = Color(0xFF1F261C);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        Text(song.title, style: const TextStyle(color: textHigh, fontSize: 28, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          '${song.bpm.toStringAsFixed(0)} BPM · ${song.tempoStable ? "إيقاع ثابت" : "إيقاع مش ثابت"} · ${song.key}',
          style: const TextStyle(color: textMid, fontSize: 13, fontFamily: 'monospace'),
        ),
        const SizedBox(height: 24),
        // living string placeholder: the animated version comes next
        for (var i = 0; i < 6; i++)
          Container(
            margin: EdgeInsets.symmetric(vertical: 5 + i * 1.6),
            height: 1 + (5 - i) * 0.35,
            color: brass.withValues(alpha: 0.35),
          ),
        const SizedBox(height: 28),
        const Text('الكوردات على البارات', style: TextStyle(color: textHigh, fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final b in song.bars) _BarChip(bar: b)],
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'أقرب مقام: ${song.maqam.isEmpty ? "—" : "${song.maqam.first.ar} (${song.maqam.first.tonic})"} · تقريبي',
                style: const TextStyle(color: textHigh, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text(song.note, style: const TextStyle(color: textMid, fontSize: 12, height: 1.6)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: raised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: brass.withValues(alpha: 0.16)),
          ),
          child: const Text(
            'دي نسخة بيانات: التحليل محسوب قبل البناء ومحطوط مع المقطع، '
            'فالشاشة بتشتغل بنفس الأرقام اللي هتتحرك عليها الأنيميشن. '
            'الحركة نفسها لسه — دي الخطوة اللي بعد كده.',
            style: TextStyle(color: textMid, fontSize: 12, height: 1.6),
          ),
        ),
      ],
    );
  }
}

class _BarChip extends StatelessWidget {
  const _BarChip({required this.bar});
  final Bar bar;

  @override
  Widget build(BuildContext context) {
    final color = switch (bar.band) {
      ConfidenceBand.sure => const Color(0xFF8FA86B),
      ConfidenceBand.unsure => const Color(0xFFC9A227),
      ConfidenceBand.guessing => const Color(0xFFB4552F),
    };
    return Container(
      width: 78,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF171C15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${bar.index}', style: const TextStyle(color: Color(0xFF6F7268), fontSize: 10, fontFamily: 'monospace')),
          Text(bar.chord, style: const TextStyle(color: Color(0xFFF2EDE3), fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Container(height: 3, color: color),
        ],
      ),
    );
  }
}
