import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Puts a picture the app painted itself where the player can find it.
///
/// The pixels come from Flutter's own renderer (`RepaintBoundary.toImage`), so nothing here takes a
/// screenshot and no plugin is involved. The platform side only writes the bytes: on Android 10 and
/// later into the gallery through MediaStore, on older versions into the app's pictures folder.
class ImageExport {
  static const _channel = MethodChannel('awtar/export');

  /// Every picture exported this session, so a test can see what was handed over even when there
  /// is no platform side (the web build used for captures).
  static final List<({String name, int bytes})> exported = <({String name, int bytes})>[];

  /// Returns where the file went, or null when this build has no way to save files.
  static Future<String?> savePng(Uint8List bytes, String name) =>
      saveFile(bytes, name, 'image/png');

  /// A document the app built itself, on the same channel: the platform only chooses the folder.
  static Future<String?> saveFile(Uint8List bytes, String name, String mime) async {
    exported.add((name: name, bytes: bytes.length));
    try {
      final out = await _channel.invokeMethod<Map<dynamic, dynamic>>('saveFile', {
        'bytes': bytes,
        'name': name,
        'mime': mime,
      });
      final folder = (out?['folder'] ?? '') as String;
      return folder.isEmpty ? name : '$name في $folder';
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
