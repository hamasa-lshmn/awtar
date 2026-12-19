import 'dart:convert';
import 'dart:typed_data';

import '../storage/deflate.dart';

/// One page of a PDF: a picture the app already painted, as raw RGB, with its pixel size.
class PdfImagePage {
  const PdfImagePage({required this.rgb, required this.width, required this.height});

  final Uint8List rgb;
  final int width;
  final int height;
}

/// A4 at 72 dots per inch, which is what a PDF calls a page.
const double _pageWidth = 595.28;
const double _pageHeight = 841.89;

/// A PDF built out of pictures the app painted itself.
///
/// No PDF library: pictures and nothing else are a small fixed structure, a catalogue, a page tree,
/// and per page one image object plus a one-line stream that draws it. The pictures are
/// Flate-compressed, which is the same deflate the framework uses inside a PNG.
Uint8List buildPdf(List<PdfImagePage> pages, {double margin = 28}) {
  final objects = <List<int>>[];

  final kids = <String>[];
  for (var i = 0; i < pages.length; i++) {
    kids.add('${3 + i * 3} 0 R');
  }
  objects.add(ascii.encode('<< /Type /Catalog /Pages 2 0 R >>'));
  objects.add(ascii.encode('<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${pages.length} >>'));

  for (var i = 0; i < pages.length; i++) {
    final page = pages[i];
    final pageNum = 3 + i * 3;
    final contentNum = pageNum + 1;
    final imageNum = pageNum + 2;

    // the card keeps its shape: as wide as the page allows, and no taller than the page
    var drawWidth = _pageWidth - margin * 2;
    var drawHeight = drawWidth * page.height / page.width;
    final maxHeight = _pageHeight - margin * 2;
    if (drawHeight > maxHeight) {
      drawHeight = maxHeight;
      drawWidth = drawHeight * page.width / page.height;
    }
    final x = (_pageWidth - drawWidth) / 2;
    final y = _pageHeight - margin - drawHeight;
    final content = 'q ${drawWidth.toStringAsFixed(2)} 0 0 ${drawHeight.toStringAsFixed(2)} '
        '${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)} cm /Im0 Do Q\n';
    final contentBytes = ascii.encode(content);

    objects.add(ascii.encode('<< /Type /Page /Parent 2 0 R '
        '/MediaBox [0 0 ${_pageWidth.toStringAsFixed(2)} ${_pageHeight.toStringAsFixed(2)}] '
        '/Resources << /XObject << /Im0 $imageNum 0 R >> >> '
        '/Contents $contentNum 0 R >>'));
    objects.add(_stream('<< /Length ${contentBytes.length} >>', contentBytes));

    final packed = deflateBytes(page.rgb);
    final filter = packed.compressed ? ' /Filter /FlateDecode' : '';
    objects.add(_stream(
      '<< /Type /XObject /Subtype /Image /Width ${page.width} /Height ${page.height} '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8$filter /Length ${packed.bytes.length} >>',
      packed.bytes,
    ));
  }

  final out = BytesBuilder(copy: false);
  out.add(ascii.encode('%PDF-1.4\n'));
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.add(ascii.encode('${i + 1} 0 obj\n'));
    out.add(objects[i]);
    out.add(ascii.encode('\nendobj\n'));
  }
  final startxref = out.length;
  final xref = StringBuffer('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    xref.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  xref.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$startxref\n%%EOF\n');
  out.add(ascii.encode(xref.toString()));
  return out.toBytes();
}

List<int> _stream(String dictionary, Uint8List body) {
  final head = ascii.encode('$dictionary\nstream\n');
  final tail = ascii.encode('\nendstream');
  return <int>[...head, ...body, ...tail];
}

/// The renderer hands back RGBA; a PDF image wants three channels, and the paper under the card is
/// opaque, so the alpha channel carries nothing worth keeping.
Uint8List rgbaToRgb(Uint8List rgba, int width, int height) {
  final pixels = width * height;
  final rgb = Uint8List(pixels * 3);
  for (var i = 0; i < pixels; i++) {
    rgb[i * 3] = rgba[i * 4];
    rgb[i * 3 + 1] = rgba[i * 4 + 1];
    rgb[i * 3 + 2] = rgba[i * 4 + 2];
  }
  return rgb;
}
