import 'dart:io';
import 'dart:typed_data';

/// The same deflate the framework's PNG encoder uses, so a page of paper costs kilobytes.
({Uint8List bytes, bool compressed}) deflateBytes(Uint8List data) =>
    (bytes: Uint8List.fromList(ZLibEncoder().convert(data)), compressed: true);

/// Inflate a raw deflate stream (used inside `.mxl` ZIP containers) with an uncompressed size cap
/// to guard against ZIP bombs. Returns null if decoding fails or exceeds [maxBytes].
Uint8List? inflateRawBytes(Uint8List data, {int maxBytes = 20 * 1024 * 1024}) {
  final sink = _CappedBytesSink(maxBytes);
  try {
    final conv = ZLibDecoder(raw: true).startChunkedConversion(sink);
    conv.add(data);
    conv.close();
    return sink.exceeded ? null : sink.builder.takeBytes();
  } catch (_) {
    return null;
  }
}

class _CappedBytesSink implements Sink<List<int>> {
  _CappedBytesSink(this.maxBytes);
  final int maxBytes;
  final BytesBuilder builder = BytesBuilder(copy: false);
  bool exceeded = false;

  @override
  void add(List<int> data) {
    if (exceeded) return;
    if (builder.length + data.length > maxBytes) {
      exceeded = true;
      throw const FormatException('uncompressed entry exceeds size cap');
    }
    builder.add(data);
  }

  @override
  void close() {}
}
