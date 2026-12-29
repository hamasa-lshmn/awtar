part of '../reference_screen.dart';

extension _MaqamTab on _ReferenceScreenState {
  Widget _maqamatTab(BuildContext context) {
    if (_error != null) {
      return Center(
          child: Text(L10n.of(context).referenceLoadFailed(_error!),
              style:
                  TextStyle(fontFamily: 'PlexArabic', color: kInkSoft)));
    }
    if (_maqamat == null) {
      return Center(child: CircularProgressIndicator(color: kInk));
    }
    final chosen = _maqam;
    final isEn = L10n.langOf(context) == AppLang.en;
    return ListView(
      controller: _maqScroll,
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 40),
      children: [
        if (chosen != null) _maqamPanel(context, chosen),
        if (chosen != null) const SizedBox(height: 6),
        for (final m in _maqamat!)
          GestureDetector(
            onTap: () {
              _update(() {
                _maqamId = m['id'] as String;
                _litIndex = -1;
              });
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _revealMaqam());
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                border: BorderDirectional(
                  bottom: BorderSide(color: kRule),
                  start: BorderSide(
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
                        Text((isEn ? m['en'] : m['ar']) as String,
                            style: TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 22,
                                color: kInk)),
                        Text((isEn ? m['ar'] : m['en']) as String,
                            style: TextStyle(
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

  /// Parses the pitch class (0..11) of a note spelling like `D`, `E♭`, `F♯`, `B♭`.
  static int _pcFromNoteSpelling(String note) {
    final trimmed = note.trim();
    if (trimmed.isEmpty) return 0;
    final base = switch (trimmed[0].toUpperCase()) {
      'C' => 0,
      'D' => 2,
      'E' => 4,
      'F' => 5,
      'G' => 7,
      'A' => 9,
      'B' => 11,
      _ => 0,
    };
    var delta = 0;
    for (final ch in trimmed.substring(1).runes) {
      final s = String.fromCharCode(ch);
      if (s == '#' || s == '♯') delta += 1;
      if (s == 'b' || s == '♭') delta -= 1;
    }
    return (base + delta + 12) % 12;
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
            style: TextStyle(
                fontFamily: 'TabMono', fontSize: 8, color: kAccent),
          ),
        if (i < degrees.length - 1)
          TextSpan(
              text: ' · ', style: TextStyle(fontSize: 11, color: kInkSoft)),
      ],
    ]));
  }

  /// The chosen maqam on its own: the pitches it actually uses, each one playable, and the neck
  /// with its degrees marked. A degree that is not on a fret is drawn hollow, because a guitar
  /// cannot play it and the app should not pretend the nearest fret is the same note.
  Widget _maqamPanel(BuildContext context, Map<String, dynamic> m) {
    final s = L10n.of(context);
    final isEn = L10n.langOf(context) == AppLang.en;
    final degrees = (m['degrees'] as List).cast<Map<String, dynamic>>();
    final rawPcs = (m['pcs'] as List?)?.map((e) => (e as num).toInt() % 12).toList();
    final rootPc = (rawPcs != null && rawPcs.isNotEmpty)
        ? rawPcs.first
        : _pcFromNoteSpelling('${degrees.first['note']}');
    final pcs = <int>[];
    final quarter = <int>{};
    for (var i = 0; i < degrees.length; i++) {
      final d = degrees[i];
      final pc = (rawPcs != null && i < rawPcs.length)
          ? rawPcs[i]
          : (rootPc + (d['semi'] as num).round()) % 12;
      pcs.add(pc);
      if ((d['cents'] as num).abs() >= 25) quarter.add(pc);
    }
    final tonicCents = (degrees.first['cents'] as num).toDouble();
    final baseTonicName = s.noteNames[rootPc];
    final tonic = tonicCents.abs() >= 25
        ? '$baseTonicName (${degrees.first['note']} ${tonicCents > 0 ? '+' : ''}${tonicCents.round()}c)'
        : baseTonicName;
    final maqamTitle = (isEn ? m['en'] : m['ar']) as String;
    final maqamSubtitle = (isEn ? m['ar'] : m['en']) as String;

    // Map ascending/descending sequence index back to degree index [0..degrees.length-1].
    int? litPc;
    if (_litIndex >= 0 && pcs.isNotEmpty) {
      if (_litIndex < pcs.length) {
        litPc = pcs[_litIndex];
      } else {
        final rev = pcs.length - 2 - (_litIndex - pcs.length);
        if (rev >= 0 && rev < pcs.length) litPc = pcs[rev];
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(s.referenceMaqamOf(maqamTitle, tonic),
            style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 24,
                color: kInk)),
        const SizedBox(height: 2),
        Text(maqamSubtitle,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton(
              onPressed: _playMaqam,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: BorderSide(color: kInk, width: 1.1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(s.referencePlayMaqam,
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _seq.playing ? _stopSequence : null,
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
                  _update(() => _litIndex = i);
                  playOneNote((degrees[i]['hz'] as num).toDouble());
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
            style: TextStyle(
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
              litPitchClass: litPc,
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
                onTap: () => _update(() => _tuningId = t.id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: _tuningId == t.id ? kInk : kRule),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(isEn ? t.nameEn : t.nameAr,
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
    _update(() => _litIndex = -1);
    _seq.play(freqs);
  }

  /// The step from one degree to the next, in the words a player uses, with the size so a "نص"
  /// is never a guess.
}
