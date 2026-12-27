import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show rootBundle;

import '../audio/melody.dart';
import '../l10n/strings.dart';
import '../models/envelope.dart';
import '../models/song_analysis.dart';
import '../export/pdf.dart' show rgbaToRgb;
import '../print/part_page.dart';
import '../print/part_sheet.dart';
import '../storage/image_export.dart';
import 'pdf_preview_screen.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// The band: what each player could take from the chart in front of them.
///
/// This is a suggestion, and it says so on every card. Nothing here is an arrangement: it reads the
/// bars the analysis already produced and gives each instrument the thing it would most likely do
/// with them, so the band starts from the same chart instead of four different ones.
class BandScreen extends StatefulWidget {
  const BandScreen({
    super.key,
    this.song,
    this.envelope,
    this.melody,
    this.openPdfOnStart = false,
    this.debugPdfPage = 0,
    this.holdMelody = false,
  });

  final SongAnalysis? song;
  final Envelope? envelope;
  final List<({double start, int midi})>? melody;

  /// Open the PDF preview as soon as the parts are ready. Only the screenshot start
  /// (AWTAR_START=pdfpreview) sets it.
  final bool openPdfOnStart;

  /// Screenshot hooks: which page of the PDF preview opens, and whether the melody line is left
  /// loading so a still can show the cards while it is still coming. Only the AWTAR_START builds
  /// set them.
  final int debugPdfPage;
  final bool holdMelody;

  @override
  State<BandScreen> createState() => _BandScreenState();
}

class _BandScreenState extends State<BandScreen> {
  SongAnalysis? _song;
  int _from = 0;

  /// The top line of the same clip the analysis came from, so flute and voice read notes and not
  /// the chord chart copied twice. Null until it loads; the cards say so while it does.
  List<({double start, int midi})>? _melody;

  /// True until the melody line has been read, so "still coming" and "nothing found" are
  /// different sentences on the voice card.
  bool _melodyLoading = true;

  /// The loudness of the same clip, which is where the strumming pattern comes from: a stroke is a
  /// rise in the envelope on a beat, not a pattern I chose for the card.
  Envelope? _env;

  /// True while a card is being painted into a picture: the button that started it is not part of
  /// the picture, so it leaves the card for that one frame.
  bool _capturing = false;

  /// One key per card, so the picture exported is that card and not the screen around it.
  final Map<String, GlobalKey> _cardKeys = <String, GlobalKey>{};

  /// Which voice range the voice card uses. His own measured range first, because a part he cannot
  /// sing is a part he will not use; the written range and an octave down are one tap away.
  int _voiceRange = 0;
  static const _voiceRanges = <(String, (int, int))>[
    ('measured', (50, 58)),
    ('written', (57, 76)),
    ('down', (48, 60)),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.song != null) {
      _song = widget.song;
      _env = widget.envelope;
      _melody = widget.holdMelody ? null : (widget.melody ?? const []);
      _melodyLoading = widget.holdMelody;
      if (widget.openPdfOnStart) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openPdf());
      }
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    Envelope? env;
    try {
      env = await Envelope.loadAsset('assets/demo/band_env.json');
    } catch (_) {
      env = null;
    }
    List<({double start, int midi})> melody = const [];
    try {
      final raw = await rootBundle.loadString('assets/demo/band_melody.json');
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final parsed = [
        for (final n in (data['notes'] as List))
          TranscribedNote(
            start: ((n as Map)['start'] as num).toDouble(),
            dur: (n['dur'] as num).toDouble(),
            midi: (n['midi'] as num).toInt(),
            cents: 0,
          )
      ];
      // octave continuity first: a note an octave off its neighbours is the tracker, not the tune
      melody = [
        for (final n in foldOctaves(parsed)) (start: n.start, midi: n.midi)
      ];
    } catch (_) {
      // no line for this clip: the cards fall back to the chart and say why
    }
    if (!mounted) return;
    setState(() {
      _song = song;
      _melody = widget.holdMelody ? null : melody;
      _melodyLoading = widget.holdMelody;
      _env = env;
    });
    if (widget.openPdfOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPdf());
    }
  }

  static const _noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  /// What each instrument can actually play, in MIDI numbers. The voice range is the one measured
  /// from his own recordings: D3 to A#3 comfortable, B2 to D#4 at the edges.
  static const _ranges = <String, (int, int)>{
    'flute': (60, 96), // C4-C7
    'voice': (50, 58), // his own measured range, D3-A#3
    'guitar': (40, 88), // E2-E6
    'piano': (21, 108), // A0-C8
  };

  /// The line moved into the instrument's range by whole octaves.
  ///
  /// The span decides the advice, not the position. A line wider than the range cannot be played in
  /// it in any octave, and that is the only case where changing key is the answer. Otherwise the
  /// octave that leaves the fewest notes outside wins, the one nearest the middle of the range on a
  /// tie, and anything still outside is counted rather than judged.
  ({List<int> notes, int shift, int span, int outside, bool tooWide, int outliers}) _fit(
      List<int> notes, (int, int) range) {
    if (notes.isEmpty) {
      return (notes: notes, shift: 0, span: 0, outside: 0, tooWide: false, outliers: 0);
    }
    final sorted = [...notes]..sort();
    final lo = sorted[(0.05 * (sorted.length - 1)).round()];
    final hi = sorted[(0.95 * (sorted.length - 1)).round()];
    final span = hi - lo;
    final outliers = notes.where((n) => n < lo || n > hi).length;
    final width = range.$2 - range.$1;
    final middle = (range.$1 + range.$2) / 2;
    var bestShift = 0;
    var bestOutside = 1 << 30;
    var bestDistance = double.infinity;
    for (var step = -4; step <= 4; step++) {
      final moved = [for (final n in notes) n + step * 12];
      final outside = moved.where((n) => n < range.$1 || n > range.$2).length;
      final centre = (moved.reduce(math.min) + moved.reduce(math.max)) / 2;
      final distance = (centre - middle).abs();
      if (outside < bestOutside || (outside == bestOutside && distance < bestDistance)) {
        bestOutside = outside;
        bestDistance = distance;
        bestShift = step;
      }
    }
    return (
      notes: [for (final n in notes) n + bestShift * 12],
      shift: bestShift,
      span: span,
      outside: bestOutside,
      tooWide: span > width,
      outliers: outliers,
    );
  }

  String _rangeNote(Strings s, String id,
      ({List<int> notes, int shift, int span, int outside, bool tooWide, int outliers}) fit) {
    final range = id == 'voice' ? _voiceRanges[_voiceRange].$2 : _ranges[id]!;
    final low = '${_noteNames[range.$1 % 12]}${range.$1 ~/ 12 - 1}';
    final high = '${_noteNames[range.$2 % 12]}${range.$2 ~/ 12 - 1}';
    return s.bandRangeNote(
      instrument: s.instrumentName(id),
      low: low,
      high: high,
      span: fit.span,
      outliers: fit.outliers,
      tooWide: fit.tooWide,
      shift: fit.shift,
      outside: fit.outside,
    );
  }

  /// The notes of the line that fall inside these bars, as MIDI, so each card can move them.
  List<int> _lineMidis(List<Bar> bars) {
    final melody = _melody;
    if (melody == null || melody.isEmpty || bars.isEmpty) return const [];
    final start = bars.first.start;
    final end = bars.last.end;
    return [
      for (final n in melody)
        if (n.start >= start && n.start < end) n.midi
    ].take(16).toList();
  }

  /// Eight bars from the chart, which is what a player reads at a time.
  List<Bar> get _window {
    final song = _song;
    if (song == null) return const [];
    final start = _from.clamp(0, song.bars.isEmpty ? 0 : song.bars.length - 1);
    final end = (start + 8).clamp(0, song.bars.length);
    return song.bars.sublist(start, end);
  }

  /// One entry per beat in the window: whether the analysis heard a stroke there, and which way the
  /// hand is moving. The direction alternates from the down stroke on the first struck beat of the
  /// bar, because that is how a hand moves; the strokes themselves are the analysis' own.
  List<({double time, bool down, bool struck})> _strokes(List<Bar> bars) {
    final env = _env;
    final song = _song;
    if (env == null || song == null || bars.isEmpty) return const [];
    final out = <({double time, bool down, bool struck})>[];
    var down = true;
    for (final beat in song.beats) {
      if (beat < bars.first.start || beat >= bars.last.end) continue;
      final i = (beat / env.hopSeconds).round();
      double at(int k) => (k >= 0 && k < env.rms.length) ? env.rms[k] : 0;
      final before = (at(i - 4) + at(i - 5) + at(i - 6)) / 3;
      final after = (at(i) + at(i + 1)) / 2;
      // a stroke is a real rise over the quiet before it, relative to how loud the clip is there
      final struck = after - before > math.max(0.0025, before * 0.35);
      final bar = song.barAt(beat);
      final isBarStart = bar != null && (beat - bar.start).abs() < 0.02;
      if (struck) {
        if (isBarStart) down = true;
        out.add((time: beat, down: down, struck: true));
        down = !down;
      } else {
        out.add((time: beat, down: down, struck: false));
      }
    }
    return out;
  }

  List<PartSheet> _parts(Strings s, List<Bar> bars) {
    final chords = chartLine(bars);
    final first = bars.isEmpty ? '—' : bars.first.parts.first.chord;
    final rawNotes = _lineMidis(bars);
    final fluteFit = _fit(rawNotes, _ranges['flute']!);
    final voiceFit = _fit(rawNotes, _voiceRanges[_voiceRange].$2);
    final fluteLine = notesLine(fluteFit.notes);
    final voiceLine = notesLine(voiceFit.notes);
    return [
      PartSheet(
        id: 'flute',
        name: s.instrumentName('flute'),
        role: s.roleMelody,
        line: fluteLine.isEmpty ? chords : fluteLine,
        chartOnly: fluteLine.isEmpty,
        note: fluteLine.isEmpty
            ? s.bandFluteChartOnly
            : s.bandFluteFromTake(_rangeNote(s, 'flute', fluteFit), first),
      ),
      PartSheet(
        id: 'piano',
        name: s.instrumentName('piano'),
        role: s.roleChordsBass,
        line: pianoLine(bars, s: s),
        note: s.bandPianoNote,
      ),
      PartSheet(
        id: 'guitar',
        name: s.instrumentName('guitar'),
        role: s.roleRhythm,
        line: shapesLine(bars),
        note: s.bandGuitarNote,
        strokes: _strokes(bars),
        strokeBars: bars,
      ),
      PartSheet(
        id: 'voice',
        name: s.instrumentName('voice'),
        role: s.roleMelodyWords,
        line: voiceLine.isEmpty ? chords : voiceLine,
        chartOnly: voiceLine.isEmpty,
        note: voiceLine.isEmpty
            ? (_melodyLoading ? s.bandVoiceLoading : s.bandVoiceChartOnly)
            : s.bandVoiceFromTake(_rangeNote(s, 'voice', voiceFit)),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final song = _song;
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: L10n.directionOf(context),
          child: song == null
              ? Center(
                  child: Text(s.bandLoading,
                      style: TextStyle(fontFamily: 'PlexArabic', color: kInkSoft)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                  children: [
                    Row(
                      children: [
                        Text(s.appName,
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12,
                                letterSpacing: 1.2,
                                color: kInkSoft,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(width: 8),
                        Container(width: 3, height: 3, decoration: BoxDecoration(color: kInkSoft, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Text(s.bandHeader, style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(s.bandTitle,
                        style: TextStyle(
                            fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 28, color: kInk, height: 1.2)),
                    const SizedBox(height: 4),
                    Text(s.bandSubtitle(_from + 1, _from + _window.length, song.bars.length),
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _nav(s.bandPrev, _from > 0 ? () => setState(() => _from = (_from - 8).clamp(0, song.bars.length - 1)) : null),
                        const SizedBox(width: 8),
                        _nav(s.bandNext,
                            _from + 8 < song.bars.length ? () => setState(() => _from = (_from + 8).clamp(0, song.bars.length - 1)) : null),
                        const SizedBox(width: 8),
                        _nav('PDF', _openPdf),
                        const Spacer(),
                        Text(s.bandBeats(song.bpm.round(), song.key),
                            style: TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final part in _parts(s, _window)) ...[
                      RepaintBoundary(
                        key: _cardKeys.putIfAbsent(part.id, () => GlobalKey()),
                        child: ColoredBox(color: kPaper, child: _card(s, part)),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(s.bandFooter,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft, height: 1.5)),
                  ],
                ),
        ),
      ),
    );
  }

  /// One player's part on its own piece of paper. The card is what gets exported, so the paper
  /// colour sits inside the boundary: the picture is a sheet, not a transparent rectangle.
  Widget _card(Strings s, PartSheet part) {
    final strokes = _strokes(_window);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(border: Border.all(color: kRule)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(part.name,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 15, fontWeight: FontWeight.w500, color: kInk)),
              const SizedBox(width: 8),
              Text(part.role,
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kAccent)),
              const Spacer(),
              _saveButton(s, part),
            ],
          ),
          const SizedBox(height: 6),
          Text(part.line,
              style: TextStyle(
                  fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 19, color: kInk, height: 1.5)),
          const SizedBox(height: 6),
          if (part.id == 'guitar' && strokes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SizedBox(
                height: 30,
                width: double.infinity,
                child: CustomPaint(painter: _StrokePainter(bars: _window, strokes: strokes)),
              ),
            ),
          if (part.id == 'voice' && !_capturing)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${s.bandVoiceRange}:',
                    style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft),
                  ),
                  for (var idx = 0; idx < _voiceRanges.length; idx++)
                    GestureDetector(
                      onTap: () => setState(() => _voiceRange = idx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: _voiceRange == idx ? kAccent : kRule,
                            width: _voiceRange == idx ? 1.4 : 1,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text(
                          idx == 0
                              ? s.bandVoiceBaritone
                              : (idx == 1 ? s.bandVoiceTenor : s.bandVoiceLow),
                          style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 9.5,
                            color: _voiceRange == idx ? kAccent : kInk,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          GestureDetector(
            onTap: part.id == 'voice'
                ? () => setState(() => _voiceRange = (_voiceRange + 1) % _voiceRanges.length)
                : null,
            child: Text(part.note,
                style: TextStyle(
                    fontFamily: 'PlexArabic',
                    fontSize: 10.5,
                    color: part.id == 'voice' ? kInk : kInkSoft)),
          ),
        ],
      ),
    );
  }

  Widget _saveButton(Strings s, PartSheet part) => _capturing
      ? const SizedBox.shrink()
      : GestureDetector(
        onTap: () => _savePart(s, part),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(border: Border.all(color: kRule)),
          child: Text(s.bandSave,
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
        ),
      );

  /// Paints the card into a PNG with the framework's own renderer and puts it in the gallery.
  Future<void> _savePart(Strings s, PartSheet part) async {
    final object = _cardKeys[part.id]?.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) return;
    setState(() => _capturing = true);
    await WidgetsBinding.instance.endOfFrame;
    final image = await object.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted) setState(() => _capturing = false);
    if (data == null) return;
    final name = 'awtar-${part.id}-bars-${_from + 1}-${_from + _window.length}.png';
    final where = await ImageExport.savePng(data.buffer.asUint8List(), name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(where ?? s.bandSavedNoPath,
          style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12)),
      backgroundColor: kInk,
      duration: const Duration(seconds: 3),
    ));
  }

  /// The band's parts as A4 pages: painted for the page, shown, then saved.
  Future<void> _openPdf() async {
    final song = _song;
    if (song == null) return;
    final bars = _window;
    final s = L10n.of(context);
    final sheets = _parts(s, bars);
    final pages = <PdfPreviewPage>[];
    for (var i = 0; i < sheets.length; i++) {
      final image = await paintPartPage(
        songTitle: pageTitle(song, s),
        meta: pageMeta(song, bars, s),
        sheet: sheets[i],
        s: s,
        bars: bars,
        pageNumber: i + 1,
        pageCount: sheets.length,
      );
      final width = image.width;
      final height = image.height;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      if (png == null || raw == null) continue;
      pages.add(PdfPreviewPage(
        png: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        rgb: rgbaToRgb(raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes), width, height),
        width: width,
        height: height,
      ));
    }
    if (!mounted || pages.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PdfPreviewScreen(
        pages: pages,
        fileName: 'awtar-band-bars-${_from + 1}-${_from + _window.length}.pdf',
        initialPage: widget.debugPdfPage,
      ),
    ));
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

/// The strumming hand over the bars: a down or up stroke on every beat the analysis heard a stroke
/// on, a dot where the beat passed without one.
class _StrokePainter extends CustomPainter {
  _StrokePainter({required this.bars, required this.strokes});

  final List<Bar> bars;
  final List<({double time, bool down, bool struck})> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final start = bars.first.start;
    final end = bars.last.end;
    final span = (end - start).clamp(0.001, 1e9);
    final paint = Paint()
      ..color = kInk.withValues(alpha: 0.8)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final faint = Paint()
      ..color = kInkSoft.withValues(alpha: 0.5)
      ..strokeWidth = 1.0;
    for (final bar in bars) {
      final x = (bar.start - start) / span * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()
        ..strokeWidth = 0.6
        ..color = kRule);
    }
    for (final s in strokes) {
      final x = (s.time - start) / span * size.width;
      if (!s.struck) {
        canvas.drawCircle(Offset(x, size.height / 2), 1.2, faint);
        continue;
      }
      final y0 = s.down ? 2.0 : size.height - 2.0;
      final y1 = s.down ? size.height - 6.0 : 6.0;
      canvas.drawLine(Offset(x, y0), Offset(x, y1), paint);
      final tip = s.down ? y1 : y0;
      final dir = s.down ? 1.0 : -1.0;
      canvas.drawLine(Offset(x, tip), Offset(x - 3, tip - 4 * dir), paint);
      canvas.drawLine(Offset(x, tip), Offset(x + 3, tip - 4 * dir), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter old) => old.strokes != strokes || old.bars != bars;
}
