import 'dart:typed_data';

/// No zlib here (the web build used for captures): the bytes are stored as they are.
({Uint8List bytes, bool compressed}) deflateBytes(Uint8List data) =>
    (bytes: data, compressed: false);
