part of '../song_screen.dart';

extension _NotebookSections on _Notebook {
  Widget _buildMasthead(BuildContext context, Strings s) {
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
                  AnimatedBuilder(
                    animation: clock,
                    builder: (_, __) => _MicMark(rms: clock.rms, active: playing),
                  ),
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
                  Text(' · ', style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                  GestureDetector(
                    onTap: onOpenBand,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(s.sheetBand,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 11,
                              color: kAccent,
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: kAccent)),
                    ),
                  ),
                  if (onOpenAudioTab != null) ...[
                    Text(' · ', style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                    GestureDetector(
                      onTap: onOpenAudioTab,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(s.audioTabExtractFromSong,
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 11,
                                color: kInk,
                                decoration: TextDecoration.underline,
                                decorationStyle: TextDecorationStyle.dotted,
                                decorationColor: kInkSoft)),
                      ),
                    ),
                  ],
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
              AnimatedBuilder(
                animation: revealAnim,
                builder: (_, __) {
                  final r = reduceMotion
                      ? 1.0
                      : Curves.easeOutCubic.transform(revealAnim.value);
                  return Align(
                    alignment: Alignment.centerRight,
                    child: Container(height: 1.2, width: 320 * r, color: kRule),
                  );
                },
              ),
            ],
          ),
        );
  }

  Widget _buildFooter(BuildContext context, Strings s) {
    final bestCapo = _SongRenderCache.of(song).bestCapo;
    return Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: kRule, width: 1)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
          child: Column(
            children: [
              // seek: tap or drag anywhere on the line
              LayoutBuilder(
                builder: (context, constraints) {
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
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _SeekPainter(
                            clock: clock,
                            duration: song.duration,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              // capo: the shapes change, the sounding chord does not
              Row(
                children: [
                  Text(s.sheetCapo,
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
                  const SizedBox(width: 8),
                  for (var c = 0; c <= 7; c++)
                    _footerChip(
                      label: '$c',
                      active: capo == c,
                      mono: true,
                      leftMargin: 4,
                      onTap: () => onCapo(c),
                    ),
                  const Spacer(),
                  if (capo > 0)
                    Flexible(
                      child: Text(
                        s.sheetCapoShape(
                          shapeFor(song.bars.isEmpty ? 'C' : song.bars.first.chord, capo,
                              key: song.key),
                          song.bars.isEmpty ? '' : spellChordForKey(song.bars.first.chord, song.key),
                        ),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft),
                      ),
                    )
                  else if (bestCapo != null && bestCapo.capo > 0)
                    GestureDetector(
                      onTap: () => onCapo(bestCapo.capo),
                      child: Text(
                        s.sheetBestCapo(bestCapo.capo),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 9.5,
                          color: kAccent,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                        ),
                      ),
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
                    ValueListenableBuilder<({int seconds, int barNumber, int fps})>(
                      valueListenable: clock.footerClock,
                      builder: (_, fc, __) => Text('fps ${fc.fps}',
                          style: TextStyle(fontFamily: 'TabMono', fontSize: 10, color: kInkSoft)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _footerChip(
                    label: s.sheetPractice,
                    active: practice,
                    hPad: 9,
                    onTap: () => onPractice(!practice),
                  ),
                  const SizedBox(width: 6),
                  _footerChip(
                    label: s.sheetMetronome,
                    active: metronome,
                    softInactive: true,
                    onTap: () => onMetronome(!metronome),
                  ),
                  const SizedBox(width: 6),
                  for (final rate in const [0.6, 0.75, 0.9, 1.0])
                    _footerChip(
                      label: rate == 1.0
                          ? '×1'
                          : '×${rate.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '')}',
                      active: speed == rate,
                      mono: true,
                      leftMargin: 4,
                      onTap: () => onSpeed(rate),
                    ),
                  const Spacer(),
                  if (practice)
                    Text(s.sheetLoop(loopFrom + 1, loopTo + 1),
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kAccent)),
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
                  Expanded(
                    child: ValueListenableBuilder<({int seconds, int barNumber, int fps})>(
                      valueListenable: clock.footerClock,
                      builder: (_, fc, __) => Row(
                        children: [
                          Text(_Notebook._fmt(fc.seconds.toDouble()),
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
                          Text(s.sheetBar(fc.barNumber),
                              style: TextStyle(
                                  fontFamily: 'PlexArabic',
                                  fontSize: 11,
                                  color: kInkSoft)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
  }

  Widget _footerChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
    bool mono = false,
    bool softInactive = false,
    double hPad = 7,
    double leftMargin = 0,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: leftMargin > 0 ? EdgeInsets.only(left: leftMargin) : null,
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 3),
        decoration: BoxDecoration(
          border: Border.all(color: active ? kAccent : kRule, width: active ? 1.4 : 1),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: mono ? 'TabMono' : 'PlexArabic',
            fontSize: 10,
            color: active ? kAccent : (softInactive ? kInkSoft : kInk),
          ),
        ),
      ),
    );
  }
}
