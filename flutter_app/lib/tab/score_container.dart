import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import 'score_parser.dart';

/// Compressed MusicXML (.mxl) is a ZIP holding one score file. Dart's ZLibDecoder handles the
/// deflate stream, so a small reader for the ZIP directory is enough — no third-party archive
/// dependency and no native code.
Uint8List? unzipMxl(List<int> bytes) {
  if (bytes.length < 30) return null;
  final data = Uint8List.fromList(bytes);
  final bd = ByteData.sublistView(data);
  // find the end-of-central-directory record
  var eocd = -1;
  for (var i = data.length - 22; i >= 0 && i > data.length - 65558; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) return null;
  final entries = bd.getUint16(eocd + 10, Endian.little);
  var offset = bd.getUint32(eocd + 16, Endian.little);

  Uint8List? best;
  var bestScore = -1;
  for (var e = 0; e < entries; e++) {
    if (offset + 46 > data.length) break;
    if (bd.getUint32(offset, Endian.little) != 0x02014b50) break;
    final method = bd.getUint16(offset + 10, Endian.little);
    final compSize = bd.getUint32(offset + 20, Endian.little);
    final nameLen = bd.getUint16(offset + 28, Endian.little);
    final extraLen = bd.getUint16(offset + 30, Endian.little);
    final commentLen = bd.getUint16(offset + 32, Endian.little);
    final localOffset = bd.getUint32(offset + 42, Endian.little);
    final name = String.fromCharCodes(data.sublist(offset + 46, offset + 46 + nameLen));
    offset += 46 + nameLen + extraLen + commentLen;

    if (name.endsWith('/')) continue;
    final lower = name.toLowerCase();
    // the score is the .xml/.musicxml inside; META-INF holds the container description
    final score = lower.endsWith('.xml') || lower.endsWith('.musicxml') ? 10 : 0;
    if (score <= bestScore) continue;

    // read the local header to find where the data starts
    if (localOffset + 30 > data.length) continue;
    if (bd.getUint32(localOffset, Endian.little) != 0x04034b50) continue;
    final lNameLen = bd.getUint16(localOffset + 26, Endian.little);
    final lExtraLen = bd.getUint16(localOffset + 28, Endian.little);
    final start = localOffset + 30 + lNameLen + lExtraLen;
    if (start + compSize > data.length) continue;
    final raw = data.sublist(start, start + compSize);
    try {
      final decoded = method == 0 ? raw : Uint8List.fromList(const ZLibDecoder(raw: true).convert(raw));
      if (decoded.length > (best?.length ?? 0)) {
        best = decoded;
        bestScore = score;
      }
    } catch (_) {
      continue;
    }
  }
  return best;
}

/// True when the bytes look like a PDF, or like a raster image of a page.
String? pictureFormatOf(List<int> bytes, String fileName) {
  if (bytes.length >= 5 && String.fromCharCodes(bytes.sublist(0, 5)) == '%PDF-') return 'PDF';
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) return 'JPEG';
  if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'PNG';
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) return 'PDF';
  if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'صورة';
  return null;
}

/// The message for a picture of a score: it is not a refusal for its own sake, it is what to do next.
String pictureMessage(String format) =>
    'الـ $format ده صورة للنوتة، مش النوتة نفسها — عشان أعمل تاب محتاج النغمات نفسها مش شكلها. '
    'حوّله الأول لـ MusicXML بأداة مجانية اسمها Audiveris (بتقرا الـ PDF والصور وتطلع MusicXML)، '
    'وبعدين ارجع اختار الملف الجديد هنا.';

/// Parse whatever he picked, handling .mxl containers and explaining pictures instead of failing.
ParsedScore parseAnything({required List<int> bytes, required String fileName}) {
  final picture = pictureFormatOf(bytes, fileName);
  if (picture != null) throw ParseException(pictureMessage(picture));

  // a ZIP container (.mxl): pull the score out of it first
  if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    final inner = unzipMxl(bytes);
    if (inner == null) throw ParseException('الملف المضغوط ده مش فيه نوتة جواه.');
    return parseScore(bytes: inner, fileName: fileName.replaceAll('.mxl', '.musicxml'));
  }
  return parseScore(bytes: bytes, fileName: fileName);
}

/// For the picker: which extensions the app will offer to open.
const scoreExtensions = ['musicxml', 'xml', 'mxl', 'mid', 'midi'];

/// A one-line explanation shown under the picker, so the expectation is set before he picks.
const scoreHint =
    'بيقبل MusicXML (.musicxml أو .xml أو .mxl المضغوط) و MIDI (.mid أو .midi). '
    'الـ PDF والصور مش هتشتغل مباشرة لأنها صورة للنوتة مش النوتة.';
