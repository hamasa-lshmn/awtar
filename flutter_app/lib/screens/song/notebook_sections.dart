part of '../song_screen.dart';

extension _NotebookSections on _Notebook {
  Widget _buildMasthead(BuildContext context, Strings s, Bar? bar) {
    return
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                  Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                          color: kInkSoft, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Text(s.appTagline,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 12,
                          color: kInkSoft)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AnalyseScreen()),
                    ),
                    child: Text(s.sheetAnalyseFile,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInk)),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TunerScreen()),
                    ),
                    child: Text(s.tunerTitle,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInkSoft)),
                  ),
                  const SizedBox(width: 10),
                  _MicMark(rms: rms, active: playing),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                song.title,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 27,
                  height: 1.1,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 6),
              // bpm · the key this song is being read in · tempo · band parts.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: onTempo,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                          s.sheetBpm(song.bpm.toStringAsFixed(0), gridLabel),
                          style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: kInk,
                            decoration: TextDecoration.underline,
                            decorationStyle: TextDecorationStyle.dotted,
                            decorationColor: kInkSoft,
                          )),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onDownbeat(-1),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      child: Text('◀',
                          style: TextStyle(fontSize: 9, color: kInkSoft, height: 1.2)),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => onDownbeat(1),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                      child: Text('▶',
                          style: TextStyle(fontSize: 9, color: kInkSoft, height: 1.2)),
                    ),
                  ),
                  Text(' · ',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                  GestureDetector(
                    onTap: onKey,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.key,
                            style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11.5,
                              color: kInk,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: kInkSoft,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Text('✎',
                              style: TextStyle(
                                  fontSize: 10, color: kAccent, height: 1.1)),
                        ],
                      ),
                    ),
                  ),
                  Text(
                      ' · ${song.tempoStable ? s.sheetTempoSteady : s.sheetTempoUnsteady}',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                  Text(' · ',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                  GestureDetector(
                    onTap: onOpenBand,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        s.sheetBand,
                        style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kAccent,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                          decorationColor: kAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (gridUnsure)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Text('✳',
                          style: TextStyle(fontSize: 9, color: kAccent, height: 1.2)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          s.sheetGridUnclear,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic', fontSize: 9.5, color: kAccent),
                        ),
                      ),
                    ],
                  ),
                ),
              if (overrideActive)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.sheetKeyOverride(detectedLabel),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 9.5,
                              color: kInkSoft),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: onKeyReset,
                        child: Text(s.sheetChange,
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 9.5,
                                color: kAccent)),
                      ),
                    ],
                  ),
                ),
              // what the marks beside the chords mean, said once, only when a key was chosen
              if (overrideActive)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(s.sheetDegreeLegend,
                      style: TextStyle(
                          fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft)),
                ),
              const SizedBox(height: 12),
              // the rule draws itself, like a line pulled with a ruler
              Align(
                alignment: Alignment.centerRight,
                child:
                    Container(height: 1.2, width: 320 * reveal, color: kRule),
              ),
            ],
          ),
        );
  }

  Widget _buildFooter(BuildContext context, Strings s, Bar? bar) {
    return
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: kRule, width: 1)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
          child: Column(
            children: [
              // seek: tap or drag anywhere on the line
              LayoutBuilder(
                builder: (context, constraints) {
                  final frac = song.duration <= 0
                      ? 0.0
                      : (position / song.duration).clamp(0.0, 1.0);
                  void seekTo(Offset local) {
                    final f = (local.dx / constraints.maxWidth).clamp(0.0, 1.0);
                    onSeek(f * song.duration);
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seekTo(d.localPosition),
                    onHorizontalDragUpdate: (d) => seekTo(d.localPosition),
                    child: SizedBox(
                      height: 22,
                      child: CustomPaint(painter: _SeekPainter(progress: frac)),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              // capo: the shapes change, the sounding chord does not
              Row(
                children: [
                  Text(s.sheetCapo,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: kInkSoft)),
                  const SizedBox(width: 8),
                  for (var c = 0; c <= 7; c++)
                    GestureDetector(
                      onTap: () => onCapo(c),
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: capo == c ? kAccent : kRule,
                              width: capo == c ? 1.4 : 1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text('$c',
                            style: TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 10,
                                color: capo == c ? kAccent : kInk)),
                      ),
                    ),
                  const Spacer(),
                  if (capo > 0)
                    Flexible(
                      child: Text(
                        s.sheetCapoShape(shapeFor(song.bars.isEmpty ? 'C' : song.bars.first.chord, capo), song.bars.isEmpty ? '' : song.bars.first.chord),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 9,
                            color: kInkSoft),
                      ),
                    )
                  else
                    Builder(
                      builder: (context) {
                        if (song.bars.isEmpty) return const SizedBox.shrink();
                        final best = suggestCapoFor([
                          for (final b in song.bars)
                            for (final p in b.parts) p.chord,
                        ]);
                        if (best.capo <= 0) return const SizedBox.shrink();
                        return GestureDetector(
                          onTap: () => onCapo(best.capo),
                          child: Text(
                            s.sheetBestCapo(best.capo),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 9.5,
                              color: kAccent,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _LegendMark(kind: 0, label: s.sheetConfident),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 1, label: s.sheetMedium),
                  const SizedBox(width: 14),
                  _LegendMark(kind: 2, label: s.sheetUnsure),
                  const Spacer(),
                  if (kDebugMode)
                    Text('fps $fps',
                        style: TextStyle(
                            fontFamily: 'TabMono',
                            fontSize: 10,
                            color: kInkSoft)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => onPractice(!practice),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        border: Border.all(color: practice ? kAccent : kRule, width: practice ? 1.4 : 1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(s.sheetPractice,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 10,
                              color: practice ? kAccent : kInk)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final rate in const [0.6, 0.75, 0.9, 1.0])
                    GestureDetector(
                      onTap: () => onSpeed(rate),
                      child: Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          border: Border.all(color: speed == rate ? kAccent : kRule, width: speed == rate ? 1.4 : 1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text(rate == 1.0 ? '×1' : '×${rate.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '')}',
                            style: TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 10,
                                color: speed == rate ? kAccent : kInk)),
                      ),
                    ),
                  const Spacer(),
                  if (practice)
                    Text(s.sheetLoop(loopFrom + 1, loopTo + 1),
                        style: TextStyle(
                            fontFamily: 'PlexArabic', fontSize: 10, color: kAccent)),
                ],
              ),
              if (practice)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      _LoopStep(
                        label: s.sheetFrom,
                        value: loopFrom + 1,
                        onMinus: loopFrom > 0 ? () => onLoop(loopFrom - 1, loopTo) : null,
                        onPlus: loopFrom < loopTo ? () => onLoop(loopFrom + 1, loopTo) : null,
                      ),
                      const SizedBox(width: 14),
                      _LoopStep(
                        label: s.sheetTo,
                        value: loopTo + 1,
                        onMinus: loopTo > loopFrom ? () => onLoop(loopFrom, loopTo - 1) : null,
                        onPlus: loopTo < song.bars.length - 1
                            ? () => onLoop(loopFrom, loopTo + 1)
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.sheetLoopHint,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  InkWell(
                    onTap: onToggle,
                    child: Icon(playing ? Icons.pause : Icons.play_arrow,
                        size: 30, color: kInk),
                  ),
                  const SizedBox(width: 6),
                  Text(_Notebook._fmt(position),
                      style: TextStyle(
                          fontFamily: 'TabMono', fontSize: 12, color: kInk)),
                  Text(' / ',
                      style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 12,
                          color: kInkSoft)),
                  Text(_Notebook._fmt(song.duration),
                      style: TextStyle(
                          fontFamily: 'TabMono',
                          fontSize: 12,
                          color: kInkSoft)),
                  const Spacer(),
                  Text(s.sheetBar(bar?.index ?? 0),
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft)),
                ],
              ),
            ],
          ),
        );
  }
}
