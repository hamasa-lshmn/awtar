part of '../reference_screen.dart';

extension _ScalesTab on _ReferenceScreenState {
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
  String _scaleNotes(Scale s, {required bool isEn}) => isEn
      ? spelledDegrees(s, _root).map((d) => d.$2).join(' · ')
      : spelledNotesAr(s, _root).join(' · ');

  Widget _scalesTab(BuildContext context) {
    final s = L10n.of(context);
    final isEn = L10n.langOf(context) == AppLang.en;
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var pc = 0; pc < 12; pc++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: GestureDetector(
                    onTap: () => _update(() => _root = pc),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: _root == pc ? kAccent : kRule,
                            width: _root == pc ? 1.5 : 1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                          isEn
                              ? noteNamesEn[pc]
                              : '${noteNamesAr[pc]} ${noteNamesEn[pc]}',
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
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
        ),
        for (final scaleRow in scales)
          GestureDetector(
            onTap: () => _update(() => _scaleId = scaleRow.id),
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                border: Border.all(
                    color: _scaleId == scaleRow.id ? kInk : kRule,
                    width: _scaleId == scaleRow.id ? 1.4 : 1),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(s.modeName(scaleRow.nameAr, scaleRow.nameEn),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                                color: _scaleId == scaleRow.id ? kInk : kInkSoft)),
                      ),
                      if (!isEn) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(scaleRow.nameEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.left,
                              style: TextStyle(
                                  fontFamily: 'PlexArabic',
                                  fontSize: 10,
                                  color: kInkSoft)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(_scaleNotes(scaleRow, isEn: isEn),
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11,
                              color: kInk)),
                      const Spacer(),
                      Text(isEn ? scaleRow.patternWh : scaleRow.patternAr,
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
            style: TextStyle(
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
                side: BorderSide(color: kInk, width: 1.1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(s.referencePlayScale,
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          isEn
                              ? degrees[i].$2
                              : '${degrees[i].$1} ${degrees[i].$2}',
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _litIndex == i ? kAccent : kInk)),
                      if (i < pcs.length - 1) ...[
                        const SizedBox(width: 4),
                        Text(_stepWord(context, scale.steps[i]),
                            style: TextStyle(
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
        Text(isEn ? scale.patternWh : scale.patternAr,
            style: TextStyle(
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
                onTap: () => _update(() => _tuningId = t.id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: _tuningId == t.id ? kAccent : kRule,
                        width: _tuningId == t.id ? 1.4 : 1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(isEn ? t.nameEn : t.nameAr,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: _tuningId == t.id ? kAccent : kInk)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(isEn && scale.noteEn.isNotEmpty ? scale.noteEn : scale.note,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
      ],
    );
  }
}
