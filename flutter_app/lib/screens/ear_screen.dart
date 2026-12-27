import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/chord_synth.dart';
import '../l10n/strings.dart';
import '../theory/ear_curriculum.dart';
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
    this.centsOffsets,
    this.options = const [],
    this.hint,
    this.anchor,
  });

  final _Kind kind;
  final List<int> midis;
  /// Optional cents offsets from `midis.first` for microtonal maqam playback (e.g. 150c, 350c, 1050c).
  final List<double>? centsOffsets;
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

  /// Authentic maqam interval profiles in cents from tonic (matching maqamat.json / MaqamWorld),
  /// preserving true neutral thirds/seconds/sevenths for Rast (350c, 1050c), Saba (150c, 400c),
  /// and Bayati (150c) instead of 12-TET piano approximations.
  static const List<List<double>> _maqamCents = [
    [0, 200, 300, 500, 700, 800, 1100, 1200], // نهاوند (Nahawand)
    [0, 100, 400, 500, 700, 800, 1000, 1200], // حجاز (Hijaz)
    [0, 150, 300, 400, 600, 800, 1000, 1100], // صبا (Saba)
    [0, 200, 350, 500, 700, 900, 1050, 1200], // رست (Rast — true neutral 3rd & 7th)
    [0, 150, 300, 500, 700, 800, 1000, 1200], // بياتي (Bayati — true neutral 2nd)
  ];

  _Question _make(_Kind kind) {
    final r = math.Random();
    switch (kind) {
      case _Kind.note:
        const degrees = [0, 2, 4, 5, 7, 9, 11];
        final midi = 52 + degrees[r.nextInt(degrees.length)];
        return _Question(kind: kind, midis: [midi], answer: _notes[midi % 12]);
      case _Kind.interval:
        final keys = _intervals.keys.toList();
        final semis = keys[r.nextInt(keys.length)];
        // Anchor in C3..A3 (48..57) so both anchor and anchor + 12 (up to A4=69) sit comfortably
        // within the 12-fret guitar neck (E2=40 .. E5=76).
        final root = 48 + const [0, 2, 4, 5, 7, 9][r.nextInt(6)];
        return _Question(
          kind: kind,
          midis: [root, root + semis],
          answer: _intervals[semis]!,
          anchor: root,
          hint: (s) => s.earFirstNoteMarked,
        );
      case _Kind.quality:
        final root = 52 + const [0, 2, 3, 5, 7, 9, 10][r.nextInt(7)];
        const shapes = <List<int>>[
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
        final keyRoot = 52 + const [0, 2, 3, 5, 7, 9, 10][r.nextInt(7)];
        const major = [0, 2, 4, 5, 7, 9, 11];
        final degree = 1 + r.nextInt(7);
        final idx = degree - 1;
        final rootOffset = major[idx];
        final thirdOffset = major[(idx + 2) % 7] + (idx + 2 >= 7 ? 12 : 0);
        final fifthOffset = major[(idx + 4) % 7] + (idx + 4 >= 7 ? 12 : 0);
        final root = keyRoot + rootOffset;
        return _Question(
          kind: kind,
          midis: [
            root,
            keyRoot + thirdOffset,
            keyRoot + fifthOffset,
          ],
          answer: '$degree',
          options: const ['1', '2', '3', '4', '5', '6', '7'],
          hint: (s) => s.earKeyMajor(_notes[keyRoot % 12]),
        );
      case _Kind.maqam:
        final count = math.min(_maqamNames.length, _maqamCents.length);
        final which = r.nextInt(count);
        final root = 55 + const [0, 2, 5, 7][r.nextInt(4)];
        final cents = _maqamCents[which];
        return _Question(
          kind: kind,
          midis: [for (final c in cents) root + (c / 100).round()],
          centsOffsets: cents,
          answer: _maqamNames[which],
          options: _maqamNames.sublist(0, count),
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
  /// reads as a bug even when the answer was right.
  String? _lastSig;

  /// Where he pressed on the neck, so the tap lands visibly instead of vanishing.
  int? _tapString;
  int? _tapFret;

  String _sig(_Question q) =>
      '${q.kind}:${q.midis.join(",")}:${q.centsOffsets?.join(",") ?? ""}:${q.answer}';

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
          if (i > 0) {
            await Future<void>.delayed(const Duration(milliseconds: 750));
          }
          if (!mounted) return;
          await _player.play(
            BytesSource(ChordSynth.tone(_hz(q.midis[i]), duration: 1.0)),
          );
        }
      } else if (q.kind == _Kind.maqam) {
        final rootMidi = q.midis.first;
        final cents = q.centsOffsets;
        final count = cents?.length ?? q.midis.length;
        for (var i = 0; i < count; i++) {
          if (!mounted) return;
          final freq = cents != null
              ? _hzWithCents(rootMidi, cents[i])
              : _hz(q.midis[i]);
          await _player.stop();
          await _player.play(BytesSource(ChordSynth.tone(freq, duration: 0.72)));
          await Future<void>.delayed(const Duration(milliseconds: 340));
        }
      } else {
        // Mix all chord tones into ONE strummed WAV buffer so notes ring out together instead of
        // cutting each other off after 90 ms on a single AudioPlayer.
        await _player.play(
          BytesSource(
            ChordSynth.strumPitches(q.midis, duration: 1.5, strumGap: 0.032),
          ),
        );
      }
    } catch (_) {
      // a device that refuses audio must not block the question
    }
    if (mounted) setState(() => _playing = false);
  }

  double _hz(int midi) => 440.0 * math.pow(2, (midi - 69) / 12).toDouble();

  double _hzWithCents(int rootMidi, double cents) =>
      440.0 * math.pow(2, (rootMidi - 69 + cents / 100.0) / 12.0).toDouble();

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
      final semis = midi - anchor;
      _answer(semis > 0 ? (_intervals[semis] ?? earNotAnInterval) : earNotAnInterval);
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
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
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
              if (_missed.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() => _showReview = !_showReview),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Text(
                        _showReview ? s.earBack : s.earMisses(_missed.length),
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 10.5,
                            color: kAccent)),
                  ),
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
                        final neckW = math.max(1.0, c.maxWidth - 18.0);
                        final neckH = math.max(1.0, h - 16.0);
                        final fret =
                            (d.localPosition.dx / neckW * 13)
                                .floor()
                                .clamp(0, 12);
                        final string =
                            (d.localPosition.dy / (neckH / 5))
                                .round()
                                .clamp(0, 5);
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
    if (i >= 0) return L10n.of(context).noteNames[i];
    return value;
  }

  Widget _feedback(_Question? q, bool answered) {
    final s = L10n.of(context);
    if (!answered || q == null) return const SizedBox(height: 6);
    final right = _picked == q.answer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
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
        _level < 5 && !_unlocked(_level)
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

/// The neck as it is drawn on paper: six strings, open column + twelve fret spaces, a heavier nut,
/// the fret numbers along the bottom, the string names down the side. No boxes.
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
    const bottomPad = 16.0;
    final width = math.max(1.0, size.width - labelW);
    final step = width / 13; // col 0 = open string (0), cols 1..12 = frets 1..12
    final gap = math.max(1.0, size.height - bottomPad) / 5;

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
    // Nut sits at col 1 (between open string col 0 and fret 1); fret wires at cols 2..13.
    for (var col = 1; col <= 13; col++) {
      final x = col * step;
      canvas.drawLine(Offset(x, 0), Offset(x, 5 * gap), col == 1 ? nut : wire);
    }
    for (var f = 0; f <= 12; f++) {
      final label = TextPainter(
        text: TextSpan(
            text: '$f',
            style: TextStyle(
                fontFamily: 'TabMono', fontSize: 8, color: kInkSoft)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
          canvas, Offset((f + 0.5) * step - label.width / 2, 5 * gap + 3));
    }

    // the position dots a player steers by (inside fret cells 3, 5, 7, 9, 12)
    for (final f in const [3, 5, 7, 9, 12]) {
      final x = (f + 0.5) * step;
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
      for (var f = 0; f <= 12; f++) {
        final midi = _openStrings[s] + f;
        final x = (f + 0.5) * step;
        final y = s * gap;
        if (tapFret != null && tapString == s && f == tapFret) {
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
        } else if (answered &&
            (q.kind == _Kind.interval
                ? midi == target
                : midi % 12 == target % 12)) {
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
