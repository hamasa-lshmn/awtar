import 'package:flutter/material.dart';

import '../models/song_analysis.dart';
import '../widgets/fretboard.dart' show voicingFor;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// The band: what each player could take from the chart in front of them.
///
/// This is a suggestion, and it says so on every card. Nothing here is an arrangement: it reads the
/// bars the analysis already produced and gives each instrument the thing it would most likely do
/// with them, so the band starts from the same chart instead of four different ones.
class BandScreen extends StatefulWidget {
  const BandScreen({super.key, this.song});

  final SongAnalysis? song;

  @override
  State<BandScreen> createState() => _BandScreenState();
}

class _Part {
  const _Part({
    required this.name,
    required this.role,
    required this.detail,
    required this.note,
  });

  final String name;
  final String role;
  final String detail;
  final String note;
}

class _BandScreenState extends State<BandScreen> {
  SongAnalysis? _song;
  int _from = 0;

  @override
  void initState() {
    super.initState();
    if (widget.song != null) {
      _song = widget.song;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final song = await SongAnalysis.loadAsset('assets/demo/analysis.json');
    if (mounted) setState(() => _song = song);
  }

  /// Eight bars from the chart, which is what a player reads at a time.
  List<Bar> get _window {
    final song = _song;
    if (song == null) return const [];
    final start = _from.clamp(0, song.bars.isEmpty ? 0 : song.bars.length - 1);
    final end = (start + 8).clamp(0, song.bars.length);
    return song.bars.sublist(start, end);
  }

  String _chordsFor(List<Bar> bars) {
    final out = <String>[];
    for (final b in bars) {
      for (final p in b.parts) {
        if (out.isEmpty || out.last != p.chord) out.add(p.chord);
      }
    }
    return out.join(' · ');
  }

  /// The guitar part as the player reads it: the shape, not the chord name.
  String _shapesFor(List<Bar> bars) {
    final seen = <String>[];
    for (final b in bars) {
      for (final p in b.parts) {
        if (!seen.contains(p.chord)) seen.add(p.chord);
      }
    }
    return seen
        .take(5)
        .map((c) => '$c ${_shapeText(c)}')
        .join(' · ');
  }

  String _shapeText(String chord) {
    final shape = voicingFor(chord);
    final out = <String>[];
    for (final f in shape) {
      out.add(f == null ? 'x' : '$f');
    }
    return out.reversed.join(''); // low E first, the way a shape is written
  }

  List<_Part> _parts(List<Bar> bars) {
    final chords = _chordsFor(bars);
    final first = bars.isEmpty ? '—' : bars.first.parts.first.chord;
    final lowest = _lowestRoot(bars);
    return [
      _Part(
        name: 'فلوت',
        role: 'اللحن',
        detail: chords,
        note: 'يمشي على نغمات الكورد، وياخد السطر الأعلى. أول كورد $first، ويبدأ من $lowest.',
      ),
      _Part(
        name: 'بيانو',
        role: 'الكوردات والقاع',
        detail: chords,
        note: 'كورد في كل بار، والباص على جذر الكورد. يسيب الفراغ للفلوت في الجمل.',
      ),
      _Part(
        name: 'جيتار',
        role: 'الإيقاع',
        detail: _shapesFor(bars),
        note: 'الأشكال المفتوحة اللي بتتعزف: من الوتر التخين للأرفع، x يعني وتر مش بيتضرب.',
      ),
      _Part(
        name: 'غنا',
        role: 'اللحن والكلام',
        detail: chords,
        note: 'الكورد بيتغير تحت الكلمة، مش فوقها: علامة الكورد تتحط عند أول كلمة في البار.',
      ),
    ];
  }

  String _lowestRoot(List<Bar> bars) {
    if (bars.isEmpty) return '—';
    return bars.first.parts.first.chord;
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: song == null
              ? const Center(
                  child: Text('بيحمّل…', style: TextStyle(fontFamily: 'PlexArabic', color: kInkSoft)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                  children: [
                    Row(
                      children: [
                        const Text('أوتار',
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12,
                                letterSpacing: 1.2,
                                color: kInkSoft,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(width: 8),
                        Container(width: 3, height: 3, decoration: const BoxDecoration(color: kInkSoft, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        const Text('الفرقة', style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('مين ياخد إيه',
                        style: const TextStyle(
                            fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 28, color: kInk, height: 1.2)),
                    const SizedBox(height: 4),
                    Text('اقتراح توزيع من الشارت، مش توزيع نهائي. البارات ${_from + 1}–${_from + _window.length} من ${song.bars.length}.',
                        style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _nav('قبل', _from > 0 ? () => setState(() => _from = (_from - 8).clamp(0, song.bars.length - 1)) : null),
                        const SizedBox(width: 8),
                        _nav('بعد',
                            _from + 8 < song.bars.length ? () => setState(() => _from = (_from + 8).clamp(0, song.bars.length - 1)) : null),
                        const Spacer(),
                        Text('${song.bpm.round()} نبضة · ${song.key}',
                            style: const TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final part in _parts(_window)) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        decoration: BoxDecoration(border: Border.all(color: kRule)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(part.name,
                                    style: const TextStyle(
                                        fontFamily: 'PlexArabic',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: kInk)),
                                const SizedBox(width: 8),
                                Text(part.role,
                                    style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kAccent)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(part.detail,
                                style: const TextStyle(
                                    fontFamily: 'Amiri',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 19,
                                    color: kInk,
                                    height: 1.5)),
                            const SizedBox(height: 6),
                            Text(part.note,
                                style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text('الاقتراحات دي مبنية على الكوردات اللي التحليل طلعها. لو الكورد غلط، الجزء كله يبقى غلط، فالتصحيح بيبدأ من الشارت.',
                        style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft, height: 1.5)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _nav(String label, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(border: Border.all(color: onTap == null ? kRule.withValues(alpha: 0.5) : kRule)),
        child: Text(label,
            style: TextStyle(
                fontFamily: 'PlexArabic',
                fontSize: 11,
                color: onTap == null ? kInkSoft.withValues(alpha: 0.4) : kInk)),
      ),
    );
  }
}
