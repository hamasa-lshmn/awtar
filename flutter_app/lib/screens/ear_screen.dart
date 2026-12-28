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

part 'ear/ear_models.dart';
part 'ear/ear_widgets.dart';
part 'ear/ear_neck_painter.dart';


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


class _EarScreenState extends State<EarScreen> {
  void _update(VoidCallback fn) => setState(fn);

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

  /// All five levels stay open so players can practice chords, intervals, or Arabic maqamat
  /// immediately without being gated behind single-note pitch identification.
  bool _unlocked(int level) => true;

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
        // Natural C-major scale (C3..B3) with C3 (48) played first as a marked reference anchor
        // so Level 1 trains real musical relative pitch instead of impossible perfect pitch.
        const degrees = [0, 2, 4, 5, 7, 9, 11];
        const anchorMidi = 48; // C3 (A-string fret 3)
        final midi = anchorMidi + degrees[r.nextInt(degrees.length)];
        return _Question(
          kind: kind,
          midis: [midi],
          answer: _notes[midi % 12],
          anchor: anchorMidi,
          options: const ['C', 'D', 'E', 'F', 'G', 'A', 'B'],
          hint: (s) => s.earFirstNoteMarked,
        );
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
      if (q.kind == _Kind.note && q.anchor != null) {
        await _player.play(
          BytesSource(ChordSynth.tone(_hz(q.anchor!), duration: 0.65)),
        );
        await Future<void>.delayed(const Duration(milliseconds: 620));
        if (!mounted) return;
        await _player.stop();
        await _player.play(
          BytesSource(ChordSynth.tone(_hz(q.midis.first), duration: 1.1)),
        );
      } else if (q.kind == _Kind.note || q.kind == _Kind.interval) {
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

}
