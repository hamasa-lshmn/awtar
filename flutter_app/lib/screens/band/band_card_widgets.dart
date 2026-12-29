part of '../band_screen.dart';

extension _BandCardWidgets on _BandScreenState {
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
                  for (var idx = 0; idx < _BandScreenState._voiceRanges.length; idx++)
                    GestureDetector(
                      onTap: () => _update(() => _voiceRange = idx),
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
                ? () => _update(() => _voiceRange = (_voiceRange + 1) % _BandScreenState._voiceRanges.length)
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
    _update(() => _capturing = true);
    await WidgetsBinding.instance.endOfFrame;
    final image = await object.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted) _update(() => _capturing = false);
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
