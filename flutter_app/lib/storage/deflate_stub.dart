import 'dart:typed_data';

/// No zlib here (the web build used for captures): the bytes are stored as they are.
({Uint8List bytes, bool compressed}) deflateBytes(Uint8List data) =>
    (bytes: data, compressed: false);

/// Raw deflate inflation is unavailable on the web stub build.
Uint8List? inflateRawBytes(Uint8List data, {int maxBytes = 20 * 1024 * 1024}) => null;
