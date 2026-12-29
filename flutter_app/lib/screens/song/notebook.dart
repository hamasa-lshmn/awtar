part of '../song_screen.dart';

class _Notebook extends StatelessWidget {
  const _Notebook({
    required this.song,
    this.tab,
    this.tabOffered = false,
    required this.clock,
    required this.revealAnim,
    required this.landingAnim,
    required this.reduceMotion,
    required this.playing,
    required this.practice,
    required this.metronome,
    required this.onMetronome,
    required this.loopFrom,
    required this.loopTo,
    required this.speed,
    required this.onPractice,
    required this.onLoop,
    required this.onSpeed,
    required this.corrected,
    required this.onChordTap,
    required this.onToggle,
    required this.onPlayBar,
    required this.tappedBar,
    required this.onSeek,
    required this.capo,
    required this.onCapo,
    required this.detectedLabel,
    required this.overrideActive,
    required this.onKey,
    required this.onKeyReset,
    required this.gridLabel,
    required this.gridUnsure,
    required this.onTempo,
    required this.onDownbeat,
    required this.pageCtrl,
    required this.page,
    required this.onPage,
    required this.onBarsPerPage,
    required this.onOpenBand,
    this.onOpenAudioTab,
  });

  final SongAnalysis song;

  /// Tab read from the audio, when there is one. Null on a strummed song.
  final MelodyTab? tab;

  /// True when a tab was attempted and not offered: the sheet says why in one line.
  final bool tabOffered;
  final _PlaybackClock clock;
  final Animation<double> revealAnim;
  final Animation<double> landingAnim;
  final bool reduceMotion;
  final bool playing;

  /// Practice: a loop over two bars and the recording slowed without moving the pitch.
  final bool practice;
  final bool metronome;
  final void Function(bool on) onMetronome;
  final int loopFrom;
  final int loopTo;
  final double speed;
  final void Function(bool on) onPractice;
  final void Function(int from, int to) onLoop;
  final void Function(double speed) onSpeed;

  /// The chords the player changed by hand, as 'bar:part'.
  final Set<String> corrected;
  final void Function(int bar, int part) onChordTap;
  final VoidCallback onToggle;
  final void Function(int barIndex) onPlayBar;
  final int tappedBar;
  final void Function(double seconds) onSeek;
  final int capo;
  final void Function(int capo) onCapo;

  /// The key the analysis named, shown small under the override so the player can always see what
  /// the app heard before they changed it.
  final String detectedLabel;
  final bool overrideActive;
  final VoidCallback onKey;
  final VoidCallback? onKeyReset;

  /// The grid control: the reading the sheet is counting in, a tap to change it, and a step for the
  /// first downbeat. On the sheet's own header, because the sheet is where the player sees it wrong.
  final String gridLabel;

  /// True when the analysis is not sure of the beat grid, so the sheet says so instead of printing
  /// a wrong grid quietly.
  final bool gridUnsure;
  final VoidCallback onTempo;
  final ValueChanged<int> onDownbeat;
  final PageController pageCtrl;
  final int page;
  final void Function(int page) onPage;
  final void Function(int barsPerPage) onBarsPerPage;
  final VoidCallback onOpenBand;
  final VoidCallback? onOpenAudioTab;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMasthead(context, s),

        // ---------- a tab was read and not offered: say why, in one line ----------
        if (tab == null && tabOffered)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
            child: Text(
              s.sheetNoTabLine,
              style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 10.5,
                  color: kInk.withValues(alpha: 0.62)),
            ),
          ),

        // ---------- what this tab is, said on the tab itself ----------
        if (tab != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
            child: Row(
              children: [
                Text(s.sheetSingleLineTab,
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 11,
                        color: kInk.withValues(alpha: 0.85))),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tabCaveat(tab!, s),
                    textAlign: TextAlign.left,
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 10.5,
                        color: kInk.withValues(alpha: 0.62)),
                  ),
                ),
              ],
            ),
          ),

        // ---------- the sheet: one readable window at a time, never the whole song ----------
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final cw = SheetPainter.contentWidth(box.maxWidth, song, capo,
                withTab: tab != null);
            final canvasSize = Size(cw, box.maxHeight);
            final perPage = SheetPainter.barsPerPageAt(
              song,
              canvasSize,
              withTab: tab != null,
              capo: capo,
            );
            onBarsPerPage(perPage);
            return PageView.builder(
              controller: pageCtrl,
              onPageChanged: onPage,
              itemCount: SheetPainter.pageCount(song, canvasSize,
                  withTab: tab != null, capo: capo),
              itemBuilder: (context, i) {
                return SingleChildScrollView(
                  // a new width is a new row: it opens at its beginning, never mid-bar
                  key: ValueKey('sheet-row-${cw.round()}'),
                  scrollDirection: Axis.horizontal,
                  physics: cw > box.maxWidth
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    width: cw,
                    height: box.maxHeight,
                    child: GestureDetector(
                      onTapDown: (details) {
                        final rbox = context.findRenderObject() as RenderBox?;
                        if (rbox == null) return;
                        final idx = SheetPainter.barIndexAt(
                            details.localPosition, rbox.size, song, i,
                            withTab: tab != null, capo: capo);
                        if (idx >= 0) onPlayBar(idx);
                      },
                      onLongPressStart: (details) {
                        if (!practice) return;
                        final rbox = context.findRenderObject() as RenderBox?;
                        if (rbox == null) return;
                        final hit = SheetPainter.chordAt(
                            details.localPosition, rbox.size, song, i,
                            withTab: tab != null, capo: capo);
                        if (hit != null) onChordTap(hit.$1, hit.$2);
                      },
                      behavior: HitTestBehavior.opaque,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: SheetPainter(
                            song: song,
                            tappedBar: tappedBar,
                            page: i,
                            capo: capo,
                            clock: clock,
                            revealAnim: revealAnim,
                            landingAnim: landingAnim,
                            reduceMotion: reduceMotion,
                            playing: playing,
                            tab: tab,
                            loopFrom: practice ? loopFrom : null,
                            loopTo: practice ? loopTo : null,
                            corrected: corrected,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          }),
        ),

        // ---------- the shape of the chord under the playhead ----------
        // not on a single line: the chord names there are a guess from one note at a time, and a
        // diagram of a guessed chord is worse than no diagram
        if (tab == null)
          ValueListenableBuilder<({String shape, String sounding})>(
            valueListenable: clock.chordUnderCursor,
            builder: (context, active, _) => _NeckPanel(
              chord: active.shape,
              capo: capo,
              sounding: active.sounding,
            ),
          ),

        _buildFooter(context, s),
      ],
    );
  }

  static String _fmt(double s) {
    final m = s ~/ 60;
    final sec = (s % 60).floor();
    return '$m:${sec.toString().padLeft(2, '0')}';
  }
}
