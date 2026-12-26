import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/note_sequence.dart';
import '../tab/tab.dart' show tunings;
import '../l10n/strings.dart';
import '../theory/scales.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// The reference screen: two tabs, المقامات and السكيلز, sharing one layout and one fretboard.
class ReferenceScreen extends StatefulWidget {
  const ReferenceScreen({super.key, this.debugLit = -1, this.debugMaqam});

  /// Screenshot hook: open on the scales tab with this step of the scale lit, as if it were
  /// playing. Only the AWTAR_START builds set it.
  final int debugLit;

  /// Screenshot hook: open on the maqam tab with this maqam chosen, so a still shows the quarter
  /// tones in place. Only the AWTAR_START builds set it.
  final String? debugMaqam;
  @override
  State<ReferenceScreen> createState() => _ReferenceScreenState();
}

class _ReferenceScreenState extends State<ReferenceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>>? _maqamat;
  String? _error;
  int _root = 0; // C
  int _litIndex = -1;
  late final NoteSequencePlayer _seq = NoteSequencePlayer(onIndex: (i) {
    if (mounted) setState(() => _litIndex = i);
  });
  String _scaleId = 'major';
  String _tuningId = 'guitar';
  String? _maqamId;
  final ScrollController _maqScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _maqScroll.dispose();
    _seq.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() {
          _maqamat = list;
          if (widget.debugLit >= 0) {
            _litIndex = widget.debugLit;
            _tabs.index = 1;
          }
          if (widget.debugMaqam != null) {
            _maqamId = widget.debugMaqam;
            _tabs.index = 0;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Scale get _scale =>
      scales.firstWhere((s) => s.id == _scaleId, orElse: () => scales.first);

  /// The sounding frequency of a pitch class, in the octave that reads best on the neck.
  double _hz(int pc, {int octave = 4}) {
    final midi = (octave + 1) * 12 + pc;
    return 440.0 * (1 << 0) * _pow2((midi - 69) / 12);
  }

  double _pow2(double x) => math.pow(2, x).toDouble();

  void _playScale() {
    final pcs = _scale.pitchClassesFrom(_root);
    // up an octave, then back down, ending on the root
    final freqs = <double>[
      for (final pc in pcs) _hz(pc),
      _hz(_root, octave: 5),
      for (final pc in pcs.reversed.skip(1)) _hz(pc),
    ];
    _seq.play(freqs);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(s.referenceTitle,
            style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 22)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: kInk,
          unselectedLabelColor: kInkSoft,
          indicatorColor: kAccent,
          labelStyle: const TextStyle(
              fontFamily: 'PlexArabic',
              fontSize: 13,
              fontWeight: FontWeight.w500),
          tabs: [Tab(text: s.referenceMaqamat), Tab(text: s.referenceScales)],
        ),
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: TabBarView(
          controller: _tabs,
          children: [
            _maqamatTab(context),
            _scalesTab(context),
          ],
        ),
      ),
    );
  }

  Widget _maqamatTab(BuildContext context) {
    if (_error != null) {
      return Center(
          child: Text(L10n.of(context).referenceLoadFailed(_error!),
              style:
                  const TextStyle(fontFamily: 'PlexArabic', color: kInkSoft)));
    }
    if (_maqamat == null)
      return const Center(child: CircularProgressIndicator(color: kInk));
    final chosen = _maqam;
    return ListView(
      controller: _maqScroll,
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 40),
      children: [
        if (chosen != null) _maqamPanel(context, chosen),
        if (chosen != null) const SizedBox(height: 6),
        for (final m in _maqamat!)
          GestureDetector(
            onTap: () {
              setState(() {
                _maqamId = m['id'] as String;
                _litIndex = -1;
              });
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _revealMaqam());
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: const BorderSide(color: kRule),
                  right: BorderSide(
                      color: chosen != null && chosen['id'] == m['id']
                          ? kAccent
                          : Colors.transparent,
                      width: 2.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m['ar'] as String,
                            style: const TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 22,
                                color: kInk)),
                        Text(m['en'] as String,
                            style: const TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 11,
                                color: kInkSoft)),
                      ],
                    ),
                  ),
                  _degreeRun(
                      (m['degrees'] as List).cast<Map<String, dynamic>>()),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Choosing a maqam should show what it sounds like, not leave the player scrolling: the panel
  /// sits under the list, so the list goes to it.
  void _revealMaqam() {
    if (!_maqScroll.hasClients) return;
    _maqScroll.jumpTo(0);
  }

  Map<String, dynamic>? get _maqam {
    final id = _maqamId;
    if (id == null || _maqamat == null) return null;
    for (final m in _maqamat!) {
      if (m['id'] == id) return m;
    }
    return null;
  }

  /// A maqam's degrees, with the ones that do not sit on a fret carrying their distance from it in
  /// cents. Without that number a maqam reads as the Western scale with the same note names, which
  /// is exactly what it is not: Bayati printed as D Eb F G A Bb C is D Phrygian on the page.
  Widget _degreeRun(List<Map<String, dynamic>> degrees) {
    return Text.rich(TextSpan(children: [
      for (var i = 0; i < degrees.length; i++) ...[
        TextSpan(
          text: '${degrees[i]['note']}',
          style: TextStyle(
            fontFamily: 'TabMono',
            fontSize: 11,
            color:
                (degrees[i]['cents'] as num).abs() >= 25 ? kAccent : kInkSoft,
          ),
        ),
        if ((degrees[i]['cents'] as num).abs() >= 25)
          TextSpan(
            text: (degrees[i]['cents'] as num) > 0
                ? '+${degrees[i]['cents']}'
                : '${degrees[i]['cents']}',
            style: const TextStyle(
                fontFamily: 'TabMono', fontSize: 8, color: kAccent),
          ),
        if (i < degrees.length - 1)
          const TextSpan(
              text: ' · ', style: TextStyle(fontSize: 11, color: kInkSoft)),
      ],
    ]));
  }

  /// The chosen maqam on its own: the pitches it actually uses, each one playable, and the neck
  /// with its degrees marked. A degree that is not on a fret is drawn hollow, because a guitar
  /// cannot play it and the app should not pretend the nearest fret is the same note.
  Widget _maqamPanel(BuildContext context, Map<String, dynamic> m) {
    final s = L10n.of(context);
    final degrees = (m['degrees'] as List).cast<Map<String, dynamic>>();
    final tonicHz = (degrees.first['hz'] as num).toDouble();
    final pcs = <int>[];
    final quarter = <int>{};
    for (final d in degrees) {
      final pc = ((d['semi'] as num).round()) % 12;
      pcs.add(pc);
      if ((d['cents'] as num).abs() >= 25) quarter.add(pc);
    }
    final rootPc = pcs.first;
    final tonic = L10n.of(context).noteNames[rootPc];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(s.referenceMaqamOf('${m['ar']}', tonic),
            style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 24,
                color: kInk)),
        const SizedBox(height: 2),
        Text(m['en'] as String,
            style: const TextStyle(
                fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton(
              onPressed: _playMaqam,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kInk, width: 1.1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(s.referencePlayMaqam,
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _seq.playing ? _seq.stop : null,
              child: Text(s.referenceStop,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 12, color: kAccent)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < degrees.length - 1; i++)
              GestureDetector(
                onTap: () {
                  _litIndex = i;
                  playOneNote(tonicHz *
                      _pow2(((degrees[i]['semi'] as num) +
                              (degrees[i]['cents'] as num) / 100.0) /
                          12));
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color:
                        _litIndex == i ? kAccent.withValues(alpha: 0.14) : null,
                    border: Border.all(color: _litIndex == i ? kAccent : kRule),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    (degrees[i]['cents'] as num).abs() >= 25
                        ? '${degrees[i]['note']} ${(degrees[i]['cents'] as num) > 0 ? '+' : ''}${degrees[i]['cents']}'
                        : '${degrees[i]['note']}',
                    style: TextStyle(
                        fontFamily: 'TabMono',
                        fontSize: 12,
                        color: _litIndex == i ? kAccent : kInk),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
            s.referenceCentsLegend,
            style: const TextStyle(
                fontFamily: 'PlexArabic',
                fontSize: 10,
                color: kInkSoft,
                height: 1.5)),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 150,
          child: CustomPaint(
            painter: _ScaleFretboardPainter(
              tuningId: _tuningId,
              pitchClasses: pcs.take(7).toSet(),
              root: rootPc,
              litPitchClass: _litIndex >= 0 && _litIndex < pcs.length
                  ? pcs[_litIndex]
                  : null,
              quarterPitchClasses: quarter,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in tunings.values)
              GestureDetector(
                onTap: () => setState(() => _tuningId = t.id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: _tuningId == t.id ? kInk : kRule),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(t.nameAr,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: _tuningId == t.id ? kInk : kInkSoft)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// The maqam's own intervals, up an octave and back, so the half-flats are heard where they
  /// belong. The cents come from the data, not from a twelve-tone table.
  void _playMaqam() {
    final m = _maqam;
    if (m == null) return;
    final degrees = (m['degrees'] as List).cast<Map<String, dynamic>>();
    final freqs = <double>[];
    for (final d in degrees) {
      freqs.add((d['hz'] as num).toDouble());
    }
    for (var i = freqs.length - 2; i >= 0; i--) {
      freqs.add(freqs[i]);
    }
    _litIndex = -1;
    _seq.play(freqs);
  }

  /// The step from one degree to the next, in the words a player uses, with the size so a "نص"
  /// is never a guess.
  String _stepWord(BuildContext context, int semitones) {
    final s = L10n.of(context);
    switch (semitones) {
      case 1:
        return s.stepHalf;
      case 2:
        return s.stepWhole;
      case 3:
        return s.stepWholeAndHalf;
      default:
        return '$semitones';
    }
  }

  /// The scale's own notes from the chosen root, the way he would say them.
  String _scaleNotes(Scale s) => spelledNotesAr(s, _root).join(' · ');

  Widget _scalesTab(BuildContext context) {
    final s = L10n.of(context);
    final scale = _scale;
    final pcs = scale.pitchClassesFrom(_root);
    final degrees = spelledDegrees(scale, _root);
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
      children: [
        // root picker
        Text(s.referenceRootNote,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
        const SizedBox(height: 6),
        // Twelve roots on one line: at 390 wide they used to wrap to a second row, which read as
        // if a note had been printed twice. One scrolling line, in order, no wrap.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var pc = 0; pc < 12; pc++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _root = pc),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: _root == pc ? kAccent : kRule,
                            width: _root == pc ? 1.5 : 1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text('${noteNamesAr[pc]} ${noteNamesEn[pc]}',
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11,
                              color: _root == pc ? kAccent : kInk)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // the scale list
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(s.referenceScalesLegend,
              style: const TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
        ),
        for (final scaleRow in scales)
          GestureDetector(
            onTap: () => setState(() => _scaleId = scaleRow.id),
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                border: Border.all(
                    color: _scaleId == scaleRow.id ? kInk : kRule,
                    width: _scaleId == scaleRow.id ? 1.4 : 1),
                borderRadius: BorderRadius.circular(3),
              ),
              // two short lines: the name gives way if it must, the notes never do, and the step
              // pattern sits beside them the way it is written on paper (ك ك ن ك ك ك ن)
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(L10n.of(context).modeName(scaleRow.nameAr, scaleRow.nameEn),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                                color: _scaleId == scaleRow.id ? kInk : kInkSoft)),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(scaleRow.nameEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.left,
                            style: const TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 10,
                                color: kInkSoft)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(_scaleNotes(scaleRow),
                          style: const TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11,
                              color: kInk)),
                      const Spacer(),
                      Text(scaleRow.patternAr,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 10,
                              color: kInk.withValues(alpha: 0.55))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        // the selected scale, spelled out
        Text(s.referenceScaleOf(s.modeName(scale.nameAr, scale.nameEn), s.noteNames[_root]),
            style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 24,
                color: kInk)),
        const SizedBox(height: 6),
        Row(
          children: [
            OutlinedButton(
              onPressed: _playScale,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kInk, width: 1.1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(s.referencePlayScale,
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _seq.playing ? _seq.stop : null,
              child: Text(s.referenceStop,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 12, color: kAccent)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // every note is tappable: hear one degree on its own
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < pcs.length; i++)
              GestureDetector(
                onTap: () => playOneNote(_hz(pcs[i])),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color:
                        _litIndex == i ? kAccent.withValues(alpha: 0.14) : null,
                    border: Border.all(color: _litIndex == i ? kAccent : kRule),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  // the note he would say, and the step that got there, together: "كاملة" on its
                  // own is a word about intervals, not a note he can play
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${degrees[i].$1} ${degrees[i].$2}',
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _litIndex == i ? kAccent : kInk)),
                      // the same meaning as the row's pattern: the step out of this note, so the
                      // tonic has no step of its own and the last chip has none either
                      if (i < pcs.length - 1) ...[
                        const SizedBox(width: 4),
                        Text(_stepWord(context, scale.steps[i]),
                            style: const TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 9.5,
                                color: kInkSoft)),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(scale.patternAr,
            style: const TextStyle(
                fontFamily: 'PlexArabic', fontSize: 11.5, color: kInkSoft)),
        const SizedBox(height: 12),
        // the fretboard, same drawing for scales and maqamat
        SizedBox(
          height: 150,
          child: CustomPaint(
            painter: _ScaleFretboardPainter(
              tuningId: _tuningId,
              pitchClasses: pcs.toSet(),
              root: _root,
              litPitchClass: _litIndex >= 0
                  ? (_litIndex < pcs.length
                      ? pcs[_litIndex]
                      : (_litIndex == pcs.length
                          ? _root
                          : pcs[pcs.length - 1 - (_litIndex - pcs.length)]))
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in tunings.values)
              GestureDetector(
                onTap: () => setState(() => _tuningId = t.id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: _tuningId == t.id ? kAccent : kRule,
                        width: _tuningId == t.id ? 1.4 : 1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(t.nameAr,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: _tuningId == t.id ? kAccent : kInk)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(scale.note,
            style: const TextStyle(
                fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
      ],
    );
  }
}

/// A small fretboard: six lines, twelve frets, the scale's notes marked, the root filled in pencil.
class _ScaleFretboardPainter extends CustomPainter {
  _ScaleFretboardPainter({
    required this.tuningId,
    required this.pitchClasses,
    required this.root,
    this.litPitchClass,
    this.quarterPitchClasses = const {},
  });
  final String tuningId;
  final Set<int> pitchClasses;
  final int root;
  final int? litPitchClass;

  /// Pitch classes whose maqam degree is not on any fret. Drawn hollow: the fret beside it is the
  /// nearest thing the instrument has, not the note itself.
  final Set<int> quarterPitchClasses;

  @override
  void paint(Canvas canvas, Size size) {
    final tuning = tunings[tuningId] ?? tunings['guitar']!;
    final strings = tuning.strings;
    const frets = 12;
    final left = 14.0;
    final right = size.width - 8;
    final top = 10.0;
    final gap = (size.height - 20) / (strings.length - 1);
    final fretW = (right - left) / frets;

    // the neck
    canvas.drawRect(
      Rect.fromLTRB(left, top - 6, right, top + gap * (strings.length - 1) + 6),
      Paint()..color = kInk.withValues(alpha: 0.03),
    );
    for (var f = 1; f <= frets; f++) {
      final x = left + f * fretW;
      canvas.drawLine(
        Offset(x, top - 6),
        Offset(x, top + gap * (strings.length - 1) + 6),
        Paint()
          ..strokeWidth = f == 1 ? 2.0 : 0.7
          ..color = kInk.withValues(alpha: f == 1 ? 0.5 : 0.28),
      );
    }
    for (var s = 0; s < strings.length; s++) {
      final y = top + s * gap;
      canvas.drawLine(
        Offset(left, y),
        Offset(right, y),
        Paint()
          ..strokeWidth = 0.6 + s * 0.12
          ..color = kInk.withValues(alpha: 0.55),
      );
    }

    for (var s = 0; s < strings.length; s++) {
      for (var f = 0; f <= frets; f++) {
        final pc = (strings[s] + f) % 12;
        if (!pitchClasses.contains(pc)) continue;
        final x = f == 0 ? left + fretW * 0.5 : left + f * fretW - fretW / 2;
        final y = top + s * gap;
        final isRoot = pc == root;
        final isLit = litPitchClass != null && pc == litPitchClass;
        if (isLit) {
          canvas.drawCircle(Offset(x, y), 8.4,
              Paint()..color = kAccent.withValues(alpha: 0.18));
        }
        canvas.drawCircle(
          Offset(x, y),
          isRoot ? 5.2 : 3.4,
          Paint()
            ..color = isRoot
                ? kAccent
                : (isLit ? kAccent : kInk.withValues(alpha: 0.55)),
        );
        if (quarterPitchClasses.contains(pc) && !isRoot) {
          canvas.drawCircle(
            Offset(x, y),
            6.6,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0
              ..color = kAccent.withValues(alpha: 0.75),
          );
        }
        if (isRoot) {
          canvas.drawCircle(
            Offset(x, y),
            7.4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..color = kAccent.withValues(alpha: 0.5),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ScaleFretboardPainter old) =>
      old.tuningId != tuningId ||
      old.root != root ||
      old.litPitchClass != litPitchClass ||
      old.quarterPitchClasses.length != quarterPitchClasses.length ||
      old.pitchClasses.length != pitchClasses.length;
}
