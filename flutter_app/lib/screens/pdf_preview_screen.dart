import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../export/pdf.dart';
import '../l10n/strings.dart';
import '../storage/image_export.dart';
import 'song_screen.dart' show kInk, kInkSoft, kPaper, kRule;

/// One page of the PDF, already painted: the picture to show, and the pixels to write.
class PdfPreviewPage {
  const PdfPreviewPage({
    required this.png,
    required this.rgb,
    required this.width,
    required this.height,
  });

  final Uint8List png;
  final Uint8List rgb;
  final int width;
  final int height;
}

/// What the PDF will be, before it is saved.
///
/// The pages here are the same pictures that go into the file, painted for A4 rather than
/// screenshotted, so nothing from the screen leaks in: no buttons, no scroll edges.
class PdfPreviewScreen extends StatefulWidget {
  const PdfPreviewScreen({
    super.key,
    required this.pages,
    required this.fileName,
    this.initialPage = 0,
  });

  final List<PdfPreviewPage> pages;
  final String fileName;

  /// Which page opens first. Zero everywhere except the screenshot builds, which need to show
  /// pages other than the first.
  final int initialPage;

  @override
  State<PdfPreviewScreen> createState() => _PdfPreviewScreenState();
}

class _PdfPreviewScreenState extends State<PdfPreviewScreen> {
  late int _page = widget.initialPage.clamp(0, widget.pages.isEmpty ? 0 : widget.pages.length - 1);
  late final PageController _ctrl = PageController(initialPage: _page);
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final bytes = buildPdf([
      for (final page in widget.pages)
        PdfImagePage(rgb: page.rgb, width: page.width, height: page.height),
    ], margin: 0);
    final where = await ImageExport.saveFile(bytes, widget.fileName, 'application/pdf');
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(where ?? L10n.of(context).pdfSavedOnPhone,
          style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12)),
      backgroundColor: kInk,
      duration: const Duration(seconds: 4),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final pages = widget.pages;
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: L10n.directionOf(context),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(border: Border.all(color: kRule)),
                        child: Text(s.pdfBack,
                            style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(s.pdfPages(pages.length),
                        style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                    const Spacer(),
                    GestureDetector(
                      onTap: _saving ? null : _save,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        decoration: BoxDecoration(border: Border.all(color: kInk)),
                        child: Text(_saving ? s.pdfSaving : s.pdfSave,
                            style: const TextStyle(
                                fontFamily: 'PlexArabic', fontSize: 12.5, color: kInk)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _ctrl,
                  itemCount: pages.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      child: AspectRatio(
                        aspectRatio: pages[i].width / pages[i].height,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            // the sheet needs an edge: on paper-coloured ground a hairline of kRule
                            // leaves the page floating and its top margin reads as an empty band
                            border: Border.all(color: kInkSoft, width: 0.8),
                            boxShadow: [
                              BoxShadow(color: kInk.withValues(alpha: 0.10), blurRadius: 6, offset: const Offset(0, 2)),
                            ],
                          ),
                          child: Image.memory(pages[i].png, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text('${_page + 1} / ${pages.length}',
                      style: const TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kInkSoft)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
