import 'dart:typed_data';

/// Why a decoded file cannot be charted, said in the player's words.
///
/// The title is what happened, the hint is what he can do about it. Neither one carries a stack
/// trace, a class name or a raw MIME type: the player is holding a song, not a decoder.
class DecodeProblem {
  const DecodeProblem(this.title, this.hint);
  final String title;
  final String hint;
}

/// The checks the analyse screen runs on what the decoder handed over, before the analyser is
/// allowed to turn it into a chart.
///
/// A decoder that returns nothing, silence, or a fraction of a second would otherwise become an
/// empty sheet with no explanation, which is the worst outcome of the three: the player cannot tell
/// a broken file from a broken app. Kept out of the widget so it can be run on real files.
DecodeProblem? checkDecoded(Float32List samples, {int sampleRate = 22050}) {
  if (samples.isEmpty) {
    return const DecodeProblem('الملف فاضي',
        'الملف اللي اخترته فاضي، مفيش فيه أي صوت. جرّب ملف تاني.');
  }
  var peak = 0.0;
  for (final value in samples) {
    final a = value.abs();
    if (a > peak) peak = a;
  }
  if (peak < 0.004) {
    return const DecodeProblem('الملف طلع ساكت',
        'الملف طلع ساكت، يعني ممكن يكون تالف أو فاضي. حوّله لـ MP3 وجرّب تاني.');
  }
  if (samples.length < sampleRate) {
    return DecodeProblem(
        'الملف قصير أوي',
        'الملف أقصر من ثانية (${(samples.length / sampleRate).toStringAsFixed(2)} ثانية بس). '
            'اختار مقطع فيه كام ثانية على الأقل.');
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
  return tail.isEmpty ? 'الصيغة دي' : tail.toUpperCase();
}
