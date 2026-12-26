import 'dart:typed_data';

/// Why a decoded file cannot be charted.
///
/// The guard knows what went wrong, not how to say it: the words belong to the language on screen,
/// so this carries the case and the one number the sentence needs. Neither the sentence nor this
/// class ever carries a stack trace, a class name or a raw MIME type.
enum DecodeProblemKind { empty, silent, tooShort }

class DecodeProblem {
  const DecodeProblem(this.kind, {this.seconds = 0});
  final DecodeProblemKind kind;
  final double seconds;
}

/// The checks the analyse screen runs on what the decoder handed over, before the analyser is
/// allowed to turn it into a chart.
///
/// A decoder that returns nothing, silence, or a fraction of a second would otherwise become an
/// empty sheet with no explanation, which is the worst outcome of the three: the player cannot tell
/// a broken file from a broken app. Kept out of the widget so it can be run on real files.
DecodeProblem? checkDecoded(Float32List samples, {int sampleRate = 22050}) {
  if (samples.isEmpty) {
    return const DecodeProblem(DecodeProblemKind.empty);
  }
  var peak = 0.0;
  for (final value in samples) {
    final a = value.abs();
    if (a > peak) peak = a;
  }
  if (peak < 0.004) {
    return const DecodeProblem(DecodeProblemKind.silent);
  }
  if (samples.length < sampleRate) {
    return DecodeProblem(DecodeProblemKind.tooShort,
        seconds: samples.length / sampleRate);
  }
  return null;
}

/// A format name the player recognises, for the sentence that says a file could not be decoded.
/// "audio/x-ms-wma" in that sentence reads like a traceback.
String friendlyFormat(String mime) {
  final m = mime.toLowerCase();
  if (m.contains('mpeg') || m.contains('mp3')) return 'MP3';
  if (m.contains('mp4') || m.contains('aac') || m.contains('m4a')) return 'M4A';
  if (m.contains('wav') || m.contains('wave')) return 'WAV';
  if (m.contains('ogg') || m.contains('opus')) return 'OGG';
  if (m.contains('flac')) return 'FLAC';
  if (m.contains('amr')) return 'AMR';
  if (m.contains('midi') || m.contains('mid')) return 'MIDI';
  // audio/x-ms-wma and the like: the last meaningful part of the subtype is what a player calls it
  final slash = m.lastIndexOf('/');
  var tail = slash >= 0 ? m.substring(slash + 1) : m;
  if (tail.startsWith('x-')) tail = tail.substring(2);
  final dash = tail.lastIndexOf('-');
  if (dash >= 0 && dash + 1 < tail.length) tail = tail.substring(dash + 1);
  return tail.isEmpty ? '?' : tail.toUpperCase();
}
