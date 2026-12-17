import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/envelope.dart';
import '../models/song_analysis.dart';
import '../widgets/fretboard.dart';

const kGround = Color(0xFF10140F);
const kSurface = Color(0xFF171C15);
const kRaised = Color(0xFF1F261C);
const kBrass = Color(0xFFE2A33C);
const kTextHigh = Color(0xFFF2EDE3);
const kTextMid = Color(0xFFA9A79B);
const kTextLow = Color(0xFF6F7268);
const kSure = Color(0xFF8FA86B);
const kUnsure = Color(0xFFC9A227);
const kGuessing = Color(0xFFB4552F);

class SongScreen extends StatefulWidget {
  const SongScreen({super.key, this.revealOnStart = true});
  final bool revealOnStart;

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> with TickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  late final Ticker _ticker;
  late final AnimationController _reveal;
  late final AnimationController _shapeSpring;

  SongAnalysis? _song;
  Envelope? _env;
  Object? _error;

  double _position = 0;
  double _smoothRms = 0;
  double _smoothCentroid = 0;
  int _fps = 0;
  int _framesThisSecond = 0;
  double _fpsWindowStart = 0;
  double _lastTick = 0;
  bool _playing = false;
  String _lastChord = '';

  @override
  void initState() {
    super.initState();
    _reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
    _shapeSpring = AnimationController(vsync: this, duration: const Duration(milliseconds: 340));
    _ticker = createTicker(_onTick)..start();
    _posSub = _player.onPositionChanged.listen((d) => _position = d.inMicroseconds / 1e6);
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        SongAnalysis.loadAsset('assets/demo/analysis.json'),
        Envelope.loadAsset('assets/demo/envelope.json'),
      ]);
      if (!mounted) return;
      setState(() {
        _song = results[0] as SongAnalysis;
        _env = results[1] as Envelope;
      });
      if (widget.revealOnStart) _reveal.forward();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _ticker.dispose();
    _reveal.dispose();
    _shapeSpring.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    if (_position == 0) {
      await _player.play(AssetSource('demo/demo.m4a'));
    } else {
      await _player.resume();
    }
    if (mounted) setState(() => _playing = true);
  }

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    final dt = _lastTick == 0 ? 0.016 : (now - _lastTick).clamp(0.001, 0.1);
    _lastTick = now;

    _framesThisSecond++;
    if (now - _fpsWindowStart >= 1.0) {
      _fps = _framesThisSecond;
      _framesThisSecond = 0;
      _fpsWindowStart = now;
    }

    var pos = _position;
    if (_playing) {
      pos += dt;
      final dur = _song?.duration ?? 0;
      if (dur > 0 && pos > dur) {
        pos = dur;
        _playing = false;
      }
    }
    final env = _env;
    if (env != null) {
      _smoothRms += (env.rmsAt(pos) - _smoothRms) * math.min(1, dt * 14);
      _smoothCentroid += (env.centroidAt(pos) - _smoothCentroid) * math.min(1, dt * 6);
    }
    final chord = _song?.barAt(pos)?.chord ?? '';
    if (chord != _lastChord && chord.isNotEmpty) {
      _lastChord = chord;
      _shapeSpring.forward(from: 0);
    }
    if (mounted) setState(() => _position = pos);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final song = _song;
    final env = _env;

    return Scaffold(
      backgroundColor: kGround,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: _error != null
              ? Center(child: Text('مش قادر أحمّل التحليل: $_error', style: const TextStyle(color: kTextMid)))
              : song == null || env == null
                  ? const Center(child: CircularProgressIndicator(color: kBrass))
                  : AnimatedBuilder(
                      animation: Listenable.merge([_reveal, _shapeSpring]),
                      builder: (context, _) {
                        final reveal = reduceMotion ? 1.0 : Curves.easeOutCubic.transform(_reveal.value);
                        return _Content(
                          song: song,
                          position: _position,
                          rms: _smoothRms,
                          centroid: _smoothCentroid,
                          reveal: reveal,
                          shapeProgress: reduceMotion ? 1.0 : _shapeSpring.value,
                          playing: _playing,
                          fps: _fps,
                          onToggle: _toggle,
                        );
                      },
                    ),
        ),
      ),
    );
  }
}

class _Content extends StatefulWidget {
  const _Content({
    required this.song,
    required this.position,
    required this.rms,
    required this.centroid,
    required this.reveal,
    required this.shapeProgress,
    required this.playing,
    required this.fps,
    required this.onToggle,
  });

  final SongAnalysis song;
  final double position;
  final double rms;
  final double centroid;
  final double reveal;
  final double shapeProgress;
  final bool playing;
  final int fps;
  final VoidCallback onToggle;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  final ScrollController _scroll = ScrollController();
  int _lastBarIndex = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final position = widget.position;
    final reveal = widget.reveal;
    final shapeProgress = widget.shapeProgress;
    final playing = widget.playing;
    final fps = widget.fps;
    final rms = widget.rms;
    final centroid = widget.centroid;
    final onToggle = widget.onToggle;
    final bar = song.barAt(position);
    final beatIndex = _beatIndex(song, position);
    final beatPhase = _beatPhase(song, position);
    final isDownbeat = beatIndex % 4 == 0;

    return Column(
      children: [
        // ---------- hero ----------
        SizedBox(
          height: 168,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: LivingStringPainter(rms: rms, centroid: centroid, position: position, reveal: reveal),
                ),
              ),
              Positioned(
                top: 14,
                right: 20,
                left: 20,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.title,
                              style: const TextStyle(color: kTextHigh, fontSize: 14, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(
                            '${song.bpm.toStringAsFixed(0)} BPM · ${song.key} · ${song.tempoStable ? "إيقاع ثابت" : "إيقاع مش ثابت"}',
                            style: const TextStyle(color: kTextLow, fontSize: 10, fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),
                    _RecordPill(rms: rms, active: playing),
                  ],
                ),
              ),
              Positioned(
                left: 20,
                bottom: 10,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AnimatedScale(
                      scale: playing ? 1.0 + 0.10 * (1 - beatPhase) : 1.0,
                      duration: const Duration(milliseconds: 90),
                      curve: Curves.easeOut,
                      child: Text(
                        bar?.chord ?? '—',
                        style: const TextStyle(
                            color: kTextHigh, fontSize: 52, height: 1, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ConfidenceLabel(bar: bar),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ---------- timeline: bars own the body of the screen ----------
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slots = _layoutSlots(song, bar, constraints.maxWidth);
              if (bar != null && bar.index != _lastBarIndex) {
                _lastBarIndex = bar.index;
                final idx = song.bars.indexWhere((b) => b.index == bar.index);
                if (idx >= 0 && idx < slots.length) {
                  final maxScroll = (slots.last.right + 14 - constraints.maxWidth).clamp(0.0, double.infinity);
                  final target = (slots[idx].center.dx - constraints.maxWidth / 2).clamp(0.0, maxScroll);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scroll.hasClients) {
                      _scroll.animateTo(target,
                          duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
                    }
                  });
                }
              }
              final totalWidth = slots.isEmpty ? constraints.maxWidth : slots.last.right + 14;
              return GestureDetector(
                onTap: onToggle,
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: totalWidth,
                    height: constraints.maxHeight,
                    child: CustomPaint(
                      painter: TimelinePainter(
                        song: song,
                        slots: slots,
                        totalWidth: totalWidth,
                        position: position,
                        reveal: reveal,
                        beatPhase: beatPhase,
                        isDownbeat: isDownbeat,
                        playing: playing,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // ---------- fretboard: dots spring to the new chord shape ----------
        Container(
          height: 104,
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBrass.withValues(alpha: 0.10)),
          ),
          child: Fretboard(chord: bar?.chord ?? 'C', progress: shapeProgress, accent: kBrass),
        ),

        // ---------- transport ----------
        SizedBox(
          height: 62,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                IconButton(
                  onPressed: onToggle,
                  iconSize: 32,
                  icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_filled, color: kBrass),
                ),
                const SizedBox(width: 6),
                Text('${_fmt(position)} / ${_fmt(song.duration)}',
                    style: const TextStyle(color: kTextMid, fontSize: 12, fontFamily: 'monospace')),
                const Spacer(),
                Text('fps $fps',
                    style: const TextStyle(color: kTextLow, fontSize: 11, fontFamily: 'monospace')),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One slot per bar: the current bar gets 1.7x the width of the others, and the row is
  /// stretched to fill the screen when it fits, scrolled when it does not.
  static List<Rect> _layoutSlots(SongAnalysis song, Bar? current, double available) {
    if (song.bars.isEmpty) return const [];
    const gap = 6.0;
    const narrow = 64.0;
    const wide = 116.0;
    final widths = song.bars
        .map<double>((b) => (current != null && b.index == current.index) ? wide : narrow)
        .toList();
    final sum = widths.fold<double>(0, (a, b) => a + b);
    final total = sum + gap * (widths.length - 1);
    if (total < available) {
      final scale = (available - gap * (widths.length - 1)) / sum;
      for (var i = 0; i < widths.length; i++) {
        widths[i] = widths[i] * scale;
      }
    }
    final out = <Rect>[];
    var x = 0.0;
    for (final w in widths) {
      out.add(Rect.fromLTWH(x, 0, w, 1));
      x += w + gap;
    }
    return out;
  }

  static String _fmt(double s) {
    final m = s ~/ 60;
    final sec = (s % 60).floor();
    return '$m:${sec.toString().padLeft(2, '0')}';
  }

  static int _beatIndex(SongAnalysis song, double position) {
    var i = 0;
    for (var k = 0; k < song.beats.length; k++) {
      if (position >= song.beats[k]) i = k;
    }
    return i;
  }

  static double _beatPhase(SongAnalysis song, double position) {
    final i = _beatIndex(song, position);
    if (i >= song.beats.length) return 0;
    final start = song.beats[i];
    final end = i + 1 < song.beats.length ? song.beats[i + 1] : start + 0.66;
    final span = (end - start).clamp(0.05, 2.0);
    return ((position - start) / span).clamp(0.0, 1.0);
  }
}

class _RecordPill extends StatelessWidget {
  const _RecordPill({required this.rms, required this.active});
  final double rms;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scale = 1 + rms * 0.35;
    return Transform.scale(
      scale: scale,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: kRaised,
          border: Border.all(color: kBrass.withValues(alpha: 0.25 + 0.5 * rms), width: 1 + rms * 1.6),
        ),
        child: Icon(Icons.mic_none, size: 15, color: kBrass.withValues(alpha: 0.5 + 0.5 * rms)),
      ),
    );
  }
}

class _ConfidenceLabel extends StatelessWidget {
  const _ConfidenceLabel({required this.bar});
  final Bar? bar;

  @override
  Widget build(BuildContext context) {
    if (bar == null) return const SizedBox.shrink();
    final (color, label) = switch (bar!.band) {
      ConfidenceBand.sure => (kSure, 'واثق'),
      ConfidenceBand.unsure => (kUnsure, 'متوسط'),
      ConfidenceBand.guessing => (kGuessing, 'مش واثق'),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: color, fontSize: 10)),
        const SizedBox(width: 5),
        Text('بار ${bar!.index}',
            style: const TextStyle(color: kTextLow, fontSize: 10, fontFamily: 'monospace')),
      ],
    );
  }
}

class LivingStringPainter extends CustomPainter {
  LivingStringPainter({
    required this.rms,
    required this.centroid,
    required this.position,
    required this.reveal,
  });

  final double rms;
  final double centroid;
  final double position;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * 0.46;
    final gap = size.height * 0.072;
    final amplitude = 3 + rms * 22;
    final rippleFreq = 1.5 + centroid * 3.5;
    for (var i = 0; i < 6; i++) {
      final thickness = 0.6 + (5 - i) * 0.28;
      final y = top + i * gap;
      final phase = position * (2.4 + i * 0.18) + i * 0.9;
      final path = Path();
      const segments = 48;
      for (var k = 0; k <= segments; k++) {
        final t = k / segments;
        final x = t * size.width;
        final envelope = math.sin(math.pi * t);
        final wave = math.sin(t * math.pi * 2 * rippleFreq + phase) * amplitude * envelope;
        final yv = y + wave * (0.4 + 0.6 * (i / 5)) * reveal;
        if (k == 0) {
          path.moveTo(x, yv);
        } else {
          path.lineTo(x, yv);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness
          ..color = kBrass.withValues(alpha: (0.16 + 0.10 * i) * reveal + 0.06 * rms),
      );
    }
  }

  @override
  bool shouldRepaint(covariant LivingStringPainter old) =>
      old.rms != rms || old.centroid != centroid || old.position != position || old.reveal != reveal;
}

class TimelinePainter extends CustomPainter {
  TimelinePainter({
    required this.song,
    required this.slots,
    required this.totalWidth,
    required this.position,
    required this.reveal,
    required this.beatPhase,
    required this.isDownbeat,
    required this.playing,
  });

  final SongAnalysis song;
  final List<Rect> slots;
  final double totalWidth;
  final double position;
  final double reveal;
  final double beatPhase;
  final bool isDownbeat;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    final w = totalWidth;
    final h = size.height;
    final barsHeight = math.min(h * 0.78, 260.0);
    final barsTop = h * 0.14 + ((h * 0.78) - barsHeight) / 2;

    // waveform silhouette across the top, drawn during the first 45% of the reveal
    final wavePhase = (reveal / 0.45).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w * wavePhase, h * 0.11));
    final path = Path();
    const points = 200;
    for (var i = 0; i <= points; i++) {
      final t = i / points;
      final v = _waveAt(song.duration * t);
      final y = h * 0.055 - v * h * 0.045;
      if (i == 0) {
        path.moveTo(t * w, y);
      } else {
        path.lineTo(t * w, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = kBrass.withValues(alpha: 0.45),
    );
    canvas.restore();

    // beat markers
    final beatReveal = ((reveal - 0.45) / 0.2).clamp(0.0, 1.0);
    if (beatReveal > 0) {
      final paint = Paint()..color = kBrass.withValues(alpha: 0.3 * beatReveal);
      for (var i = 0; i < song.beats.length; i++) {
        final x = (song.beats[i] / song.duration) * w;
        final local = ((beatReveal * song.beats.length) - i).clamp(0.0, 1.0);
        canvas.drawRect(Rect.fromLTWH(x, h * 0.115, 1, 5 * local), paint);
      }
    }

    // bars
    final barReveal = ((reveal - 0.65) / 0.35).clamp(0.0, 1.0);
    for (var i = 0; i < song.bars.length && i < slots.length; i++) {
      final bar = song.bars[i];
      final slot = slots[i];
      final local = ((barReveal * song.bars.length) - i).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final scale = Curves.easeOutBack.transform(local);
      final isCurrent = position >= bar.start && position < bar.end;
      final rect = Rect.fromLTWH(slot.left, barsTop, slot.width, barsHeight);
      final r = Rect.fromCenter(
        center: rect.center,
        width: rect.width * scale,
        height: rect.height * (isCurrent ? 1.0 : 0.94),
      );
      final color = switch (bar.band) {
        ConfidenceBand.sure => kSure,
        ConfidenceBand.unsure => kUnsure,
        ConfidenceBand.guessing => kGuessing,
      };
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(10)),
        Paint()..color = isCurrent ? kRaised : kSurface,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(10)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isCurrent ? 1.8 : 0.8
          ..color = color.withValues(alpha: isCurrent ? 0.95 : 0.4),
      );
      _confidenceStrip(canvas, r, bar.band, color);

      var fontSize = isCurrent ? 24.0 : 18.0;
      late TextPainter tp;
      do {
        tp = TextPainter(
          text: TextSpan(
            text: bar.chord,
            style: TextStyle(color: kTextHigh.withValues(alpha: local), fontSize: fontSize, fontWeight: FontWeight.w700),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: r.width - 12);
        if (!tp.didExceedMaxLines) break;
        fontSize -= 1;
      } while (fontSize > 9);
      tp.paint(canvas, Offset(r.center.dx - tp.width / 2, r.center.dy - tp.height / 2 - 4));
    }

    // beat pulse at the playhead
    final px = (position / song.duration) * w;
    if (playing && reveal >= 0.99) {
      final strength = isDownbeat ? 1.0 : 0.55;
      canvas.drawCircle(
        Offset(px, barsTop + barsHeight / 2),
        6 + 26 * beatPhase * strength,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = kBrass.withValues(alpha: (1 - beatPhase) * 0.35 * strength),
      );
    }
    canvas.drawLine(
      Offset(px, barsTop - 6),
      Offset(px, barsTop + barsHeight + 6),
      Paint()
        ..color = kBrass.withValues(alpha: 0.9)
        ..strokeWidth = 1.6,
    );
  }

  void _confidenceStrip(Canvas canvas, Rect r, ConfidenceBand band, Color color) {
    final strip = Rect.fromLTWH(r.left + 10, r.bottom - 12, r.width - 20, 3);
    switch (band) {
      case ConfidenceBand.sure:
        canvas.drawRect(strip, Paint()..color = color);
      case ConfidenceBand.unsure:
        for (var x = strip.left; x < strip.right; x += 5) {
          canvas.drawRect(Rect.fromLTWH(x, strip.top, 2.6, 3), Paint()..color = color);
        }
      case ConfidenceBand.guessing:
        for (var x = strip.left; x < strip.right; x += 5) {
          canvas.drawCircle(Offset(x + 1, strip.top + 1.5), 1.1, Paint()..color = color);
        }
    }
  }

  double _waveAt(double seconds) {
    var bestD = double.infinity;
    for (final b in song.beats) {
      final d = (b - seconds).abs();
      if (d < bestD) bestD = d;
    }
    return (1 - (bestD / 0.16).clamp(0.0, 1.0)) * 0.8 + 0.1;
  }

  @override
  bool shouldRepaint(covariant TimelinePainter old) =>
      old.position != position ||
      old.reveal != reveal ||
      old.beatPhase != beatPhase ||
      old.playing != playing ||
      old.totalWidth != totalWidth;
}
