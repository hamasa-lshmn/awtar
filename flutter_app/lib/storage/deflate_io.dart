import 'dart:io';
import 'dart:typed_data';

/// The same deflate the framework's PNG encoder uses, so a page of paper costs kilobytes.
({Uint8List bytes, bool compressed}) deflateBytes(Uint8List data) =>
    (bytes: Uint8List.fromList(ZLibEncoder().convert(data)), compressed: true);
