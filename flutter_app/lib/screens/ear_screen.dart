import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../theory/ear_curriculum.dart';
import '../theory/keys.dart';
import '../theory/scales.dart' show noteNamesAr;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Ear training in five levels, each one kind of question, answered on the instrument.
///
/// The rule that shapes the screen: a level opens only when the one before it is actually known,
/// so the record is per level and it persists. Nothing is timed, every question replays for free,
/// and a wrong answer is kept so it can be heard again rather than just counted.
class EarScreen extends StatefulWidget {
  const EarScreen({super.key, this.startLevel = 1, this.debugMisses, this.debugAnswered});

  final int startLevel;

  /// A still cannot tap a wrong answer, so a capture can start with a record of misses already in
  /// hand: --dart-define=AWTAR_START=earmiss. The phone build never passes this.
  final Map<String, int>? debugMisses;

  /// Screenshot hook (AWTAR_START=earanswered): open with a wrong answer already on the neck, so
  /// a still shows where the tap landed and what the screen offers next.
  final bool? debugAnswered;

  @override
  State<EarScreen> createState() => _EarScreenState();
}

enum _Kind { note, interval, quality, degree, maqam }

const _levels = <_Kind>[
  _Kind.note,
  _Kind.interval,
  _Kind.quality,
  _Kind.degree,
  _Kind.maqam
];


const _notes = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B'
];
const _openStrings = [
  64,
  59,
  55,
  50,
  45,
  40
]; // thin e on top, low E at the bottom
const _stringLabels = ['e', 'B', 'G', 'D', 'A', 'E'];

const _intervals = earIntervals;
const _qualities = earQualities;
const _maqamNames = earMaqamat;

class _Question {
  _Question({
    required this.kind,
    required this.midis,
    required this.answer,
    this.options = const [],
    this.hint,
    this.anchor,
  });

  final _Kind kind;
  final List<int> midis;
  final String answer;
  final List<String> options;
  /// The line above the neck, built from the strings at paint time: a hint fixed in one language
  /// would stay Arabic in an English screen.
  final String Function(Strings)? hint;

  /// The note already shown on the neck (interval level), so the player answers the distance.
  final int? anchor;
}

class _EarScreenState extends State<EarScreen> {
  final AudioPlayer _player = AudioPlayer();
  late int _level = widget.startLevel.clamp(1, 5);
  final Map<int, List<int>> _score = {
    for (var i = 0; i < 5; i++) i: [0, 0]
  }; // [right, asked]
  final List<({_Question q, String picked, int level})> _missed = [];
  // What he actually got wrong, per level, by the answer he should have given. A score per level
  // says how he is doing; this says what to practise, and it is what the next question leans on.
  final Map<int, Map<String, int>> _missByLevel = {
    for (var i = 0; i < 5; i++) i: <String, int>{}
  };
  _Question? _q;
  String? _picked;
  bool _playing = false;
  int _streak = 0;
  bool _showReview = false;

  @override
  void initState() {
    super.initState();
    if (widget.debugAnswered == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _answerAtNeck(3, 5);
      });
    }
    final seed = widget.debugMisses;
    if (seed != null) _missByLevel[_level - 1]!.addAll(seed);
    _restore();
    _next();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ the record

  static const _channel = MethodChannel('awtar/state');
  static const _storeKey = 'ear:v1';

  Future<void> _restore() async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': _storeKey});
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final levels = (data['levels'] as List?) ?? const [];
      for (var i = 0; i < levels.length && i < 5; i++) {
        final row = (levels[i] as List).cast<num>();
        _score[i] = [row[0].toInt(), row[1].toInt()];
      }
      final misses = (data['misses'] as List?) ?? const [];
      for (var i = 0; i < misses.length && i < 5; i++) {
        final m = (misses[i] as Map?) ?? const {};
        _missByLevel[i] = {
          for (final e in m.entries) e.key.toString(): (e.value as num).toInt(),
        };
      }
      if (mounted) setState(() {});
    } catch (_) {
      // a corrupt record starts over rather than blocking the screen
    }
  }

  Future<void> _persist() async {
    final payload = jsonEncode({
      'levels': [for (var i = 0; i < 5; i++) _score[i]],
      'misses': [for (var i = 0; i < 5; i++) _missByLevel[i]],
    });
    try {
      await _channel.invokeMethod('save', {'key': _storeKey, 'value': payload});
    } on MissingPluginException {
      // the web capture build keeps nothing; the phone build does
    } on PlatformException {
      // ignore: losing a training record is not worth failing the screen
    }
  }

  bool _unlocked(int level) {
    if (level == 0) return true;
    final prev = _score[level - 1]!;
    return prev[1] >= 10 && prev[0] / prev[1] >= 0.7;
  }

  // ------------------------------------------------------------------ questions

  _Question _make(_Kind kind) {
    final r = math.Random();
    switch (kind) {
      case _Kind.note:
        const degrees = [0, 2, 4, 5, 7, 9, 11];
        final midi = 60 + degrees[r.nextInt(degrees.length)];
        return _Question(kind: kind, midis: [midi], answer: _notes[midi % 12]);
      case _Kind.interval:
        final keys = _intervals.keys.toList();
        final semis = keys[r.nextInt(keys.length)];
        final root = 60 + [0, 2, 5, 7][r.nextInt(4)];
        return _Question(
          kind: kind,
          midis: [root, root + semis],
          answer: _intervals[semis]!,
          anchor: root,
          hint: (s) => s.earFirstNoteMarked,
        );
      case _Kind.quality:
        final root = 60 + [0, 2, 3, 5, 7, 9, 10][r.nextInt(7)];
        final shapes = <List<int>>[
          [0, 4, 7],
          [0, 3, 7],
          [0, 3, 6],
          [0, 4, 8],
        ];
        final which = r.nextInt(4);
        return _Question(
          kind: kind,
          midis: [for (final s in shapes[which]) root + s],
          answer: _qualities[which],
          options: _qualities,
        );
      case _Kind.degree:
        final keyRoot = 60 + [0, 2, 3, 5, 7, 9, 10][r.nextInt(7)];
        final major = [0, 2, 4, 5, 7, 9, 11];
        final degrees = [0, 2, 4, 5, 7, 9, 11];
        final degree = 1 + r.nextInt(7);
        final root = keyRoot + degrees[degree - 1];
        final third = major[(degree - 1 + 2) % 7] + (degree + 1 > 7 ? 12 : 0);
        final fifth = major[(degree - 1 + 4) % 7] + (degree + 3 > 7 ? 12 : 0);
        return _Question(
          kind: kind,
          midis: [
            root,
            root + (third - degrees[degree - 1]),
            root + (fifth - degrees[degree - 1])
          ],
          answer: '$degree',
          options: const ['1', '2', '3', '4', '5', '6', '7'],
          hint: (s) => s.earKeyMajor(_notes[keyRoot % 12]),
        );
      case _Kind.maqam:
        final which = r.nextInt(4);
        const scales = <List<int>>[
          [0, 2, 3, 5, 7, 8, 11], // nahawand
          [0, 1, 4, 5, 7, 8, 11], // hijaz
          [0, 1, 3, 4, 7, 8, 10], // saba
          [0, 2, 4, 5, 7, 9, 11], // rast on the piano's equal temperament
        ];
        final root = 60 + [0, 2, 5, 7][r.nextInt(4)];
        return _Question(
          kind: kind,
          midis: [for (final s in scales[which]) root + s],
          answer: _maqamNames[which],
          options: _maqamNames,
        );
    }
  }

  /// Two questions in five come back to something he has got wrong at this level; the rest are
  /// fresh, so the drill keeps covering the level instead of grinding one interval forever.
  _Question _makeWeighted(_Kind kind) {
    final tally = _missByLevel[_level - 1]!;
    if (tally.isEmpty || math.Random().nextDouble() >= 0.4) return _make(kind);
    final weak = tally.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final wanted = weak.first.key;
    for (var i = 0; i < 40; i++) {
      final q = _make(kind);
      if (q.answer == wanted) return q;
    }
    return _make(kind);
  }

  /// The answer he keeps missing, said plainly, in the language on screen.
  String? _weakest(Strings s) {
    final tally = _missByLevel[_level - 1]!;
    if (tally.isEmpty) return null;
    final e = (tally.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first;
    final n = e.value == 1
        ? s.earOnce
        : (e.value == 2 ? s.earTwice : s.earTimes(e.value));
    return s.earWeakest(s.earAnswer(e.key), n);
  }

  /// The question on screen, so the next one cannot be the same one again: a question that repeats
  //// reads as a bug even when the answer was right.
  String? _lastSig;

  /// Where he pressed on the neck, so the tap lands visibly instead of vanishing.
  int? _tapString;
  int? _tapFret;

  String _sig(_Question q) => '${q.kind}:${q.midis.join(",")}:${q.answer}';

  void _next() {
    setState(() {
      var q = _makeWeighted(_levels[_level - 1]);
      for (var i = 0; i < 12 && _sig(q) == _lastSig; i++) {
        q = _makeWeighted(_levels[_level - 1]);
      }
      _lastSig = _sig(q);
      _q = q;
      _picked = null;
      _tapString = null;
      _tapFret = null;
      _showReview = false;
    });
  }

  // ------------------------------------------------------------------ sound

  Future<void> _play(_Question q) async {
    if (_playing) return;
    setState(() => _playing = true);
    try {
      await _player.stop();
      if (q.kind == _Kind.note || q.kind == _Kind.interval) {
        for (var i = 0; i < q.midis.length; i++) {
          if (i > 0)
            await Future<void>.delayed(const Duration(milliseconds: 800));
          await _player
              .play(BytesSource(_pluck(_hz(q.midis[i]), seconds: 1.0)));
        }
      } else if (q.kind == _Kind.maqam) {
        for (var i = 0; i < q.midis.length; i++) {
          await _player
              .play(BytesSource(_pluck(_hz(q.midis[i]), seconds: 0.7)));
          await Future<void>.delayed(const Duration(milliseconds: 330));
        }
      } else {
        // a chord is strummed, not stacked: that is how it is heard on the instrument
        for (var i = 0; i < q.midis.length; i++) {
          await _player
              .play(BytesSource(_pluck(_hz(q.midis[i]), seconds: 1.2)));
          await Future<void>.delayed(const Duration(milliseconds: 90));
        }
      }
    } catch (_) {
      // a device that refuses audio must not block the question
    }
    if (mounted) setState(() => _playing = false);
  }

  double _hz(int midi) => 440.0 * math.pow(2, (midi - 69) / 12).toDouble();

  /// A plucked string, not the app's sustained generator: a burst of noise round the loop, a
  /// lowpass in the feedback, and a decay that dies like a guitar does. Ear training on a
  /// synthesizer pad teaches the pad; this is the sound he actually plays.
  Uint8List _pluck(double hz, {double seconds = 1.0, double amp = 0.5}) {
    const rate = 22050;
    final n = (seconds * rate).round();
    final period = math.max(2, (rate / hz).round());
    final buf = Float64List(n);
    final rnd = math.Random(11);
    for (var i = 0; i < period && i < n; i++) {
      buf[i] = (rnd.nextDouble() * 2 - 1) * 0.6;
    }
    for (var i = period; i < n; i++) {
      final a = buf[i - period];
      final b = i - period - 1 >= 0 ? buf[i - period - 1] : 0.0;
      buf[i] = 0.5 * (a + b) * 0.997;
    }
    var peak = 1e-9;
    for (final v in buf) {
      if (v.abs() > peak) peak = v.abs();
    }
    final out = Uint8List(44 + n * 2);
    void put32(int at, int v) {
      out[at] = v & 0xff;
      out[at + 1] = (v >> 8) & 0xff;
      out[at + 2] = (v >> 16) & 0xff;
      out[at + 3] = (v >> 24) & 0xff;
    }

    out.setAll(0, 'RIFF'.codeUnits);
    put32(4, 36 + n * 2);
    out.setAll(8, 'WAVE'.codeUnits);
    out.setAll(12, 'fmt '.codeUnits);
    put32(16, 16);
    out[20] = 1;
    out[22] = 1;
    put32(24, rate);
    put32(28, rate * 2);
    out[32] = 2;
    out[34] = 16;
    out.setAll(36, 'data'.codeUnits);
    put32(40, n * 2);
    for (var i = 0; i < n; i++) {
      final v = (buf[i] / peak * amp * 32767).clamp(-32768, 32767).toInt();
      out[44 + i * 2] = v & 0xff;
      out[45 + i * 2] = (v >> 8) & 0xff;
    }
    return out;
  }

  // ------------------------------------------------------------------ answers

  void _answer(String value) {
    final q = _q;
    if (q == null || _picked != null) return;
    final right = value == q.answer;
    setState(() {
      _picked = value;
      final row = _score[_level - 1]!;
      row[1]++;
      if (right) {
        row[0]++;
        _streak++;
      } else {
        _streak = 0;
        _missed.add((q: q, picked: value, level: _level));
        final tally = _missByLevel[_level - 1]!;
        tally[q.answer] = (tally[q.answer] ?? 0) + 1;
      }
    });
    _persist();
  }

  /// Tapping the neck answers a note question with the pitch the player pressed.
  void _answerAtNeck(int string, int fret) {
    final q = _q;
    if (q == null || _picked != null) return;
    setState(() {
      _tapString = string;
      _tapFret = fret;
    });
    final midi = _openStrings[string] + fret;
    if (q.kind == _Kind.note) {
      _answer(_notes[midi % 12]);
    } else if (q.kind == _Kind.interval) {
      final anchor = q.anchor;
      if (anchor == null) return;
      final semis = (midi - anchor).abs();
      _answer(_intervals[semis] ?? earNotAnInterval);
    }
  }

  int get _right => _score[_level - 1]![0];
  int get _asked => _score[_level - 1]![1];

  // ------------------------------------------------------------------ ui

  @override
  Widget build(BuildContext context) {
    final q = _q;
    final answered = _picked != null;
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: L10n.directionOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              if (_showReview)
                Expanded(child: _review())
              else ...[
                const SizedBox(height: 14),
                _playButton(answered),
                const SizedBox(height: 16),
                if (q != null &&
                    (q.kind == _Kind.note || q.kind == _Kind.interval))
                  Expanded(child: _neck(q, answered, _picked))
                else
                  Expanded(child: _options(q, answered)),
                _feedback(q, answered),
                _footer(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _arabic(int n) => '$n';

  Widget _header() {
    final s = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(s.earAppName,
                  style: TextStyle(
                      fontFamily: 'PlexArabic',
                      fontSize: 12,
                      letterSpacing: 1.2,
                      color: kInkSoft,
                      fontWeight: FontWeight.w500)),
              const SizedBox(width: 8),
              Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                      color: kInkSoft, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(s.earTitle,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
              const Spacer(),
              if (_streak >= 3)
                Text(s.earStreak(_streak),
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 10,
                        color: kAccent)),
            ],
          ),
          const SizedBox(height: 10),
          Text(s.earLevelTitle(_level),
              style: TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 26,
                  color: kInk,
                  height: 1.2)),
          const SizedBox(height: 4),
          Text(s.earScore(_right, math.max(10, _asked)),
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
          if (_weakest(s) != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(_weakest(s)!,
                  style: TextStyle(
                      fontFamily: 'PlexArabic',
                      fontSize: 10.5,
                      color: kAccent)),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 1; i <= 5; i++) ...[
                GestureDetector(
                  onTap: _unlocked(i - 1)
                      ? () => setState(() {
                            _level = i;
                            _next();
                          })
                      : null,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: i == _level ? kAccent : kRule,
                          width: i == _level ? 1.4 : 1),
                    ),
                    child: Text(
                      s.earLevelTitle(i),
                      style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 10.5,
                        color: i == _level
                            ? kAccent
                            : _unlocked(i - 1)
                                ? kInk
                                : kInkSoft.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              if (_missed.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() => _showReview = !_showReview),
                  child: Text(
                      _showReview ? s.earBack : s.earMisses(_missed.length),
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10.5,
                          color: kAccent)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _playButton(bool answered) {
    final s = L10n.of(context);
    final q = _q;
    if (answered) {
      // the answer is in: the step he needs is the next question, and hearing it again is the
      // second thing, not the only thing on screen
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: _next,
                child: Container(
                  height: 66,
                  alignment: Alignment.center,
                  color: kInk,
                  child: Text(s.earNextQuestion,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 18,
                          color: kPaper,
                          fontWeight: FontWeight.w500)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (q != null) _play(q);
                },
                child: Container(
                  height: 66,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border.all(color: kInk, width: 1.2)),
                  child: Text(s.earPlayAgain,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 13,
                          color: _playing ? kInkSoft : kInk)),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: GestureDetector(
        onTap: () {
          if (q != null) _play(q);
        },
        child: Container(
          height: 74,
          alignment: Alignment.center,
          color: _playing ? kInk.withValues(alpha: 0.85) : kInk,
          child: Text(s.earListen,
              style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 19,
                  color: kPaper,
                  fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }

  /// The neck, six strings by five frets, is the answer sheet for the first two levels: a player
  /// answers where on the instrument the note is, not which letter looks familiar.
  Widget _neck(_Question q, bool answered, String? picked) {
    final s = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 2, 22, 2),
      child: Column(
        children: [
          Text(
            answered
                ? (picked == q.answer
                    ? s.earRight(_streak)
                    : s.earWrong)
                : (q.kind == _Kind.interval
                    ? s.earTapInterval
                    : s.earTapNote),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: 'PlexArabic',
                fontSize: 11.5,
                color: answered && picked != q.answer ? kAccent : kInk),
          ),
          if (q.hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(q.hint!(s),
                  style: TextStyle(
                      fontFamily: 'PlexArabic',
                      fontSize: 10.5,
                      color: kInkSoft)),
            ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final h = math.min(c.maxHeight, 430.0);
              return Column(
                children: [
                  SizedBox(
                    height: h,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        final fret =
                            (d.localPosition.dx / (c.maxWidth - 18) * 13)
                                .floor()
                                .clamp(0, 12);
                        final string =
                            (d.localPosition.dy / h * 6).floor().clamp(0, 5);
                        _answerAtNeck(string, fret);
                      },
                      child: CustomPaint(
                        size: Size(c.maxWidth, h),
                        painter: _NeckPainter(
                            q: q,
                            answered: answered,
                            picked: _picked,
                            tapString: _tapString,
                            tapFret: _tapFret),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text(_streak >= 2 ? s.earStreak(_streak) : s.earStreakNone,
                          style: TextStyle(
                              fontFamily: 'PlexArabic',
                              fontSize: 10.5,
                              color: _streak >= 2 ? kAccent : kInkSoft)),
                      const Spacer(),
                      if (_missed.isNotEmpty)
                        GestureDetector(
                          onTap: () => _play(_missed.last.q),
                          child: Text(s.earListenLastMiss,
                              style: TextStyle(
                                  fontFamily: 'PlexArabic',
                                  fontSize: 10.5,
                                  color: kInk)),
                        ),
                    ],
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _options(_Question? q, bool answered) {
    final s = L10n.of(context);
    if (q == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 4),
      child: Column(
        children: [
          if (q.hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(q.hint!(s),
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
            ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in q.options)
                  GestureDetector(
                    onTap: () => _answer(option),
                    child: Container(
                      width: (MediaQuery.of(context).size.width - 44 - 16) /
                          (q.options.length > 5 ? 4 : 3),
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border.all(color: kRule),
                        color: !answered
                            ? kPaper
                            : option == q.answer
                                ? kAccent.withValues(alpha: 0.12)
                                : option == _picked
                                    ? kInk.withValues(alpha: 0.06)
                                    : kPaper,
                      ),
                      child: Text(
                        s.earAnswer(option),
                        style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
                          color: !answered
                              ? kInk
                              : option == q.answer
                                  ? kAccent
                                  : kInkSoft,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The answer as he says it: the same Arabic note names the reference screen uses, so a wrong
  /// answer does not switch to Latin letters in the middle of an Arabic sentence.
  String _answerAr(String value) {
    final i = _notes.indexOf(value);
    // one name, in the language on screen: the old line printed the Arabic name and the Latin one
    // side by side, which in English read as "No, it was A# A".
    if (i >= 0) return L10n.of(context).noteNames[i];
    return value;
  }

  Widget _feedback(_Question? q, bool answered) {
    final s = L10n.of(context);
    if (!answered || q == null) return const SizedBox(height: 6);
    final right = _picked == q.answer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
      // Expanded, not Spacer: a long answer sentence and the Next button used to be laid out on
      // top of each other, because the Text took whatever width it wanted and the button followed
      // it. The sentence now takes the room that is left and wraps.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                right ? s.earCorrect : s.earWasAnswer(_answerAr(q.answer)),
                softWrap: true,
                style: TextStyle(
                    fontFamily: 'PlexArabic',
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: right ? kInk : kAccent),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
              onPressed: _next,
              child: Text(s.earNext,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 13, color: kInk))),
        ],
      ),
    );
  }

  Widget _footer() {
    final s = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 2, 22, 12),
      child: Text(
        _unlocked(_level) && _level < 5
            ? s.earLevelLocked
            : s.earFooter,
        style: TextStyle(
            fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft),
      ),
    );
  }

  Widget _review() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
      itemCount: _missed.length,
      separatorBuilder: (_, __) => Divider(color: kRule, height: 1),
      itemBuilder: (context, i) {
        final s = L10n.of(context);
        final m = _missed[_missed.length - 1 - i];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${s.earLevelTitle(m.level)}: ${s.earAnswer(m.q.answer)}',
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 13, color: kInk)),
          subtitle: Text(s.earYourAnswer(s.earAnswer(m.picked)),
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
          trailing: IconButton(
            icon: Icon(Icons.play_arrow, color: kInk, size: 20),
            onPressed: () => _play(m.q),
          ),
        );
      },
    );
  }
}

/// The neck as it is drawn on paper: six strings, five fret spaces, a heavier nut, the fret numbers
/// along the top, the string names down the side. No boxes.
class _NeckPainter extends CustomPainter {
  _NeckPainter({
    required this.q,
    required this.answered,
    required this.picked,
    this.tapString,
    this.tapFret,
  });

  final _Question q;
  final bool answered;
  final String? picked;

  /// Where he pressed: a ring on the spot, filled when it was right, so a tap is a thing he can
  /// see rather than a silence.
  final int? tapString;
  final int? tapFret;

  @override
  void paint(Canvas canvas, Size size) {
    const labelW = 18.0;
    final width = size.width - labelW;
    final step = width / 13;
    final gap = size.height / 5;

    final wire = Paint()
      ..strokeWidth = 0.7
      ..color = kInk.withValues(alpha: 0.35);
    final nut = Paint()
      ..strokeWidth = 2.4
      ..color = kInk.withValues(alpha: 0.8);

    for (var s = 0; s < 6; s++) {
      final y = s * gap;
      canvas.drawLine(Offset(0, y), Offset(width, y), wire);
      final label = TextPainter(
        text: TextSpan(
            text: _stringLabels[s],
            style: TextStyle(
                fontFamily: 'TabMono', fontSize: 9, color: kInkSoft)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(width + 4, y - label.height / 2));
    }
    for (var f = 0; f <= 13; f++) {
      final x = f * step;
      canvas.drawLine(Offset(x, 0), Offset(x, 5 * gap), f == 0 ? nut : wire);
      if (f > 0 && f <= 12) {
        final label = TextPainter(
          text: TextSpan(
              text: '$f',
              style: TextStyle(
                  fontFamily: 'TabMono', fontSize: 8, color: kInkSoft)),
          textDirection: TextDirection.ltr,
        )..layout();
        // the number sits under the fret space it belongs to, so a dot and its number line up
        label.paint(
            canvas, Offset((f - 0.5) * step - label.width / 2, 5 * gap + 3));
      }
    }

    // the position dots a player steers by
    for (final f in const [3, 5, 7, 9, 12]) {
      final x = (f - 0.5) * step;
      if (f == 12) {
        canvas.drawCircle(Offset(x, gap * 1.6), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
        canvas.drawCircle(Offset(x, gap * 3.4), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
      } else {
        canvas.drawCircle(Offset(x, gap * 2.5), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
      }
    }

    final target = q.kind == _Kind.note ? q.midis.first : q.midis.last;
    final anchor = q.anchor;
    for (var s = 0; s < 6; s++) {
      for (var f = 0; f < 12; f++) {
        final midi = _openStrings[s] + f;
        final x = (f + 0.5) * step;
        final y = s * gap;
        if (tapFret != null && tapString == s && f == tapFret) {
      final x = (f + 0.5) * step;
      canvas.drawCircle(
          Offset(x, y),
          6,
          Paint()
            ..color = kAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
    if (anchor != null && midi == anchor) {
          canvas.drawCircle(Offset(x, y), 5, Paint()..color = kAccent);
        } else if (answered && midi % 12 == target % 12) {
          canvas.drawCircle(
              Offset(x, y),
              4.5,
              Paint()
                ..color = kAccent.withValues(alpha: 0.35)
                ..style = PaintingStyle.fill);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NeckPainter old) =>
      old.answered != answered ||
      old.q != q ||
      old.picked != picked ||
      old.tapString != tapString ||
      old.tapFret != tapFret;
}
