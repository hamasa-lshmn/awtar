import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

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

  /// The top line of the same clip the analysis came from, so flute and voice read notes and not
  /// the chord chart copied twice. Null until it loads; the cards say so while it does.
  List<({double start, int midi})>? _melody;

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
    List<({double start, int midi})> melody = const [];
    try {
      final raw = await rootBundle.loadString('assets/demo/demo_melody.json');
      final data = jsonDecode(raw) as Map<String, dynamic>;
      melody = [
        for (final n in (data['notes'] as List))
          (start: ((n as Map)['start'] as num).toDouble(), midi: (n['midi'] as num).toInt())
      ];
    } catch (_) {
      // no line for this clip: the cards fall back to the chart and say why
    }
    if (!mounted) return;
    setState(() {
      _song = song;
      _melody = melody;
    });
  }

  static const _noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  /// The notes of the line that fall inside these bars, with their octave.
  String _lineFor(List<Bar> bars) {
    final melody = _melody;
    if (melody == null || melody.isEmpty || bars.isEmpty) return '';
    final start = bars.first.start;
    final end = bars.last.end;
    final inside = melody.where((n) => n.start >= start && n.start < end).toList();
    if (inside.isEmpty) return '';
    return inside
        .take(16)
        .map((n) => '${_noteNames[n.midi % 12]}${n.midi ~/ 12 - 1}')
        .join(' ');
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
    final line = _lineFor(bars);
    final first = bars.isEmpty ? '—' : bars.first.parts.first.chord;
    final lowest = _lowestRoot(bars);
    return [
      _Part(
        name: 'فلوت',
        role: 'اللحن',
        detail: line.isEmpty ? chords : line,
        note: line.isEmpty
            ? 'مفيش سطر أعلى واضح في المقاطع دي، فالفلوت يمشي على نغمات الكورد.'
            : 'السطر الأعلى من نفس التسجيل اللي الشارت اتحلل منه. أول كورد $first، ويبدأ من $lowest.',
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
        detail: line.isEmpty ? chords : line,
        note: 'نفس السطر الأعلى، والكورد بيتغير تحت الكلمة مش فوقها: علامة الكورد عند أول كلمة في البار.',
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
