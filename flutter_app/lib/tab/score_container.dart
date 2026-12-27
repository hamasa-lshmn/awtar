import 'dart:convert';
import 'dart:typed_data';

import '../storage/deflate.dart';
import 'score_parser.dart';

const int _kMaxUncompressedBytes = 20 * 1024 * 1024; // 20 MB ZIP bomb guard

class _ZipEntry {
  const _ZipEntry({
    required this.name,
    required this.method,
    required this.compSize,
    required this.uncompSize,
    required this.localOffset,
  });

  final String name;
  final int method;
  final int compSize;
  final int uncompSize;
  final int localOffset;
}

/// Compressed MusicXML (.mxl) is a ZIP holding a `META-INF/container.xml` pointer and one score
/// file. Reads `container.xml` `<rootfile full-path="...">` first, falls back to the largest
/// non-`META-INF` `.musicxml`/`.xml` entry, bounds-checks all offsets, and caps inflated bytes at
/// 20 MB.
Uint8List? unzipMxl(List<int> bytes) {
  if (bytes.length < 30) return null;
  final data = Uint8List.fromList(bytes);
  final bd = ByteData.sublistView(data);
  // Find the end-of-central-directory record.
  var eocd = -1;
  for (var i = data.length - 22; i >= 0 && i > data.length - 65558; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) return null;
  final entryCount = bd.getUint16(eocd + 10, Endian.little);
  var offset = bd.getUint32(eocd + 16, Endian.little);
  if (offset >= data.length) return null;

  final entries = <_ZipEntry>[];
  for (var e = 0; e < entryCount; e++) {
    if (offset + 46 > data.length) break;
    if (bd.getUint32(offset, Endian.little) != 0x02014b50) break;
    final method = bd.getUint16(offset + 10, Endian.little);
    final compSize = bd.getUint32(offset + 20, Endian.little);
    final uncompSize = bd.getUint32(offset + 24, Endian.little);
    final nameLen = bd.getUint16(offset + 28, Endian.little);
    final extraLen = bd.getUint16(offset + 30, Endian.little);
    final commentLen = bd.getUint16(offset + 32, Endian.little);
    final localOffset = bd.getUint32(offset + 42, Endian.little);
    if (offset + 46 + nameLen > data.length) break;
    final name = utf8.decode(
      data.sublist(offset + 46, offset + 46 + nameLen),
      allowMalformed: true,
    );
    final nextOffset = offset + 46 + nameLen + extraLen + commentLen;
    if (nextOffset > data.length || nextOffset <= offset) break;
    offset = nextOffset;
    if (!name.endsWith('/')) {
      entries.add(_ZipEntry(
        name: name,
        method: method,
        compSize: compSize,
        uncompSize: uncompSize,
        localOffset: localOffset,
      ));
    }
  }

  Uint8List? extract(_ZipEntry entry) {
    if (entry.uncompSize > _kMaxUncompressedBytes ||
        entry.compSize > _kMaxUncompressedBytes) {
      return null;
    }
    if (entry.localOffset + 30 > data.length) return null;
    if (bd.getUint32(entry.localOffset, Endian.little) != 0x04034b50) return null;
    final lNameLen = bd.getUint16(entry.localOffset + 26, Endian.little);
    final lExtraLen = bd.getUint16(entry.localOffset + 28, Endian.little);
    final start = entry.localOffset + 30 + lNameLen + lExtraLen;
    if (start < 0 || start + entry.compSize > data.length) return null;
    final raw = Uint8List.sublistView(data, start, start + entry.compSize);
    if (entry.method == 0) {
      if (raw.length > _kMaxUncompressedBytes) return null;
      return Uint8List.fromList(raw);
    }
    if (entry.method == 8) {
      return inflateRawBytes(raw, maxBytes: _kMaxUncompressedBytes);
    }
    return null;
  }

  // 1. Standard MXL lookup: META-INF/container.xml -> <rootfile full-path="...">
  for (final entry in entries) {
    if (entry.name.toLowerCase() == 'meta-inf/container.xml') {
      final containerBytes = extract(entry);
      if (containerBytes != null) {
        final containerXml = utf8.decode(containerBytes, allowMalformed: true);
        final match = RegExp(r'''full-path\s*=\s*["']([^"']+)["']''')
            .firstMatch(containerXml);
        final rootPath = match?.group(1)?.trim();
        if (rootPath != null && rootPath.isNotEmpty) {
          for (final cand in entries) {
            if (cand.name == rootPath ||
                cand.name.toLowerCase() == rootPath.toLowerCase()) {
              final decoded = extract(cand);
              if (decoded != null) return decoded;
            }
          }
        }
      }
      break;
    }
  }

  // 2. Fallback: largest .musicxml / .xml outside META-INF/.
  Uint8List? best;
  var bestScore = -1;
  for (final entry in entries) {
    final lower = entry.name.toLowerCase();
    if (lower.startsWith('meta-inf/')) continue;
    final score = lower.endsWith('.musicxml')
        ? 20
        : (lower.endsWith('.xml') ? 10 : 0);
    if (score <= 0 || score < bestScore) continue;
    final decoded = extract(entry);
    if (decoded == null) continue;
    if (score > bestScore || decoded.length > (best?.length ?? 0)) {
      best = decoded;
      bestScore = score;
    }
  }
  return best;
}

/// True when the bytes look like a PDF, or like a raster image of a page.
/// Returns a language-neutral format token (`'PDF'`, `'JPEG'`, `'PNG'`, `'IMAGE'`) so the UI
/// strings layer localises it cleanly in both Arabic and English.
String? pictureFormatOf(List<int> bytes, String fileName) {
  if (bytes.length >= 5 && String.fromCharCodes(bytes.sublist(0, 5)) == '%PDF-') return 'PDF';
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) return 'JPEG';
  if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'PNG';
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) return 'PDF';
  if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'IMAGE';
  return null;
}

/// Parse whatever he picked, handling .mxl containers and explaining pictures instead of failing.
ParsedScore parseAnything({required List<int> bytes, required String fileName}) {
  final picture = pictureFormatOf(bytes, fileName);
  if (picture != null) throw ParseException(ParseErrorKind.picture, value: picture);

  // a ZIP container (.mxl): pull the score out of it first
  if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    final inner = unzipMxl(bytes);
    if (inner == null) throw ParseException(ParseErrorKind.zipEmpty);
    return parseScore(bytes: inner, fileName: fileName.replaceAll('.mxl', '.musicxml'));
  }
  return parseScore(bytes: bytes, fileName: fileName);
}

/// For the picker: which extensions the app will offer to open.
const scoreExtensions = ['musicxml', 'xml', 'mxl', 'mid', 'midi'];
