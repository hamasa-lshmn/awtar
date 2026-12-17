import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/envelope.dart';
import '../models/song_analysis.dart';

const kGround = Color(0xFF10140F);
const kSurface = Color(0xFF171C15);
const kRaised = Color(0xFF1F261C);
const kBrass = Color(0xFFE2A33C);
const kBrassDeep = Color(0xFFA9761F);
const kTextHigh = Color(0xFFF2EDE3);
const kTextMid = Color(0xFFA9A79B);
const kTextLow = Color(0xFF6F7268);
const kSure = Color(0xFF8FA86B);
const kUnsure = Color(0xFFC9A227);
const kGuessing = Color(0xFFB4552F);

/// Song screen: playback, living string, three-phase reveal, beat pulse.
class SongScreen extends StatefulWidget {
  const SongScreen({super.key, this.revealOnStart = true});

  /// When false the reveal is skipped (used by the reduced-motion path and tests).
  final bool revealOnStart;

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> with SingleTickerProviderStateMixin {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  late final Ticker _ticker;
  late final AnimationController _reveal;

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

  @override
  void initState() {
    super.initState();
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _ticker = createTicker(_onTick)..start();
    _posSub = _player.onPositionChanged.listen((d) {
      _position = d.inMicroseconds / 1e6;
    });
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
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      setState(() => _playing = false);
      return;
    }
    if (_position == 0) {
      await _player.play(AssetSource('demo/demo.m4a'));
    } else {
      await _player.resume();
    }
    setState(() => _playing = true);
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
      final targetRms = env.rmsAt(pos);
      final targetCentroid = env.centroidAt(pos);
      // spring smoothing: k=210, d=26 approximated per frame
      _smoothRms += (targetRms - _smoothRms) * math.min(1, dt * 14);
      _smoothCentroid += (targetCentroid - _smoothCentroid) * math.min(1, dt * 6);
    }
    if (mounted) {
      setState(() {
        _position = pos;
        if (!_playing && _position > 0.01) _playing = false;
      });
    }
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
                      animation: _reveal,
                      builder: (context, _) {
                        final reveal = reduceMotion ? 1.0 : Curves.easeOutCubic.transform(_reveal.value);
                        return _Content(
                          song: song,
                          env: env,
                          position: _position,
                          rms: _smoothRms,
                          centroid: _smoothCentroid,
                          reveal: reveal,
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

class _Content extends StatelessWidget {
  const _Content({
    required this.song,
    required this.env,
    required this.position,
    required this.rms,
    required this.centroid,
    required this.reveal,
    required this.playing,
    required this.fps,
    required this.onToggle,
  });

  final SongAnalysis song;
  final Envelope env;
  final double position;
  final double rms;
  final double centroid;
  final double reveal;
  final bool playing;
  final int fps;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final currentBar = song.barAt(position);
    final beatIndex = _beatIndex(song, position);
    final isDownbeat = beatIndex % 4 == 0;
    final beatPhase = _beatPhase(song, position);

    return Column(
      children: [
        // ---- hero: title + living string + current chord
        SizedBox(
          height: 220,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: LivingStringPainter(
                    rms: rms,
                    centroid: centroid,
                    position: position,
                    reveal: reveal,
                  ),
                ),
              ),
              Positioned(
                top: 18,
                right: 20,
                left: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      style: const TextStyle(color: kTextHigh, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${song.bpm.toStringAsFixed(0)} BPM · ${song.key} · ${song.tempoStable ? "إيقاع ثابت" : "إيقاع مش ثابت"}',
                      style: const TextStyle(color: kTextLow, fontSize: 11, fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 20,
                bottom: 16,
                child: AnimatedScale(
                  scale: playing ? 1.0 + 0.12 * beatPhase : 1.0,
                  duration: const Duration(milliseconds: 90),
                  curve: Curves.easeOut,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentBar?.chord ?? '—',
                        style: const TextStyle(
                          color: kTextHigh,
                          fontSize: 56,
                          height: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _ConfidenceLabel(bar: currentBar),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // ---- timeline: bars + playhead + beat pulse
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: GestureDetector(
              onTap: onToggle,
              child: CustomPaint(
                painter: TimelinePainter(
                  song: song,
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
        ),

        // ---- transport
        Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              IconButton(
                onPressed: onToggle,
                iconSize: 34,
                icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_filled, color: kBrass),
              ),
              const SizedBox(width: 8),
              Text(
                '${_fmt(position)} / ${_fmt(song.duration)}',
                style: const TextStyle(color: kTextMid, fontSize: 12, fontFamily: 'monospace'),
              ),
              const Spacer(),
              Text(
                'fps $fps',
                style: const TextStyle(color: kTextLow, fontSize: 11, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
      ],
    );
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
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color, fontSize: 11)),
        const SizedBox(width: 6),
        Text('بار ${bar!.index}', style: const TextStyle(color: kTextLow, fontSize: 11, fontFamily: 'monospace')),
      ],
    );
  }
}

/// Six strings whose amplitude comes from the real RMS of the clip, thickness from the string
/// index, and whose fine ripple comes from the spectral centroid (brightness).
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
    final top = size.height * 0.42;
    final gap = size.height * 0.075;
    final amplitude = 4 + rms * 26;
    final rippleFreq = 1.5 + centroid * 3.5;
    for (var i = 0; i < 6; i++) {
      final thickness = 0.6 + (5 - i) * 0.28;
      final y = top + i * gap;
      final phase = position * (2.4 + i * 0.18) + i * 0.9;
      final path = Path();
      final segments = 48;
      for (var k = 0; k <= segments; k++) {
        final t = k / segments;
        final x = t * size.width;
        final envelope = math.sin(math.pi * t); // pinned at both ends
        final wave = math.sin(t * math.pi * 2 * rippleFreq + phase) * amplitude * envelope;
        final yv = y + wave * (0.4 + 0.6 * (i / 5)) * reveal;
        if (k == 0) {
          path.moveTo(x, yv);
        } else {
          path.lineTo(x, yv);
        }
      }
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..color = kBrass.withValues(alpha: (0.16 + 0.10 * i) * reveal + 0.06 * rms);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant LivingStringPainter old) =>
      old.rms != rms || old.centroid != centroid || old.position != position || old.reveal != reveal;
}

/// Three-phase reveal (waveform draw → beat drops → chord snap) plus the live timeline:
/// bars with confidence strips, a playhead and a beat pulse that is stronger on the downbeat.
class TimelinePainter extends CustomPainter {
  TimelinePainter({
    required this.song,
    required this.position,
    required this.reveal,
    required this.beatPhase,
    required this.isDownbeat,
    required this.playing,
  });

  final SongAnalysis song;
  final double position;
  final double reveal;
  final double beatPhase;
  final bool isDownbeat;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final barsTop = h * 0.16;
    final barsHeight = math.min(h * 0.42, 150.0);

    // ---- waveform band (drawn first 45% of the reveal)
    final wavePhase = (reveal / 0.45).clamp(0.0, 1.0);
    final waveRect = Rect.fromLTWH(0, 0, w, h * 0.13);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w * wavePhase, waveRect.height));
    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = kBrass.withValues(alpha: 0.55);
    final path = Path();
    const points = 160;
    for (var i = 0; i <= points; i++) {
      final t = i / points;
      final x = t * w;
      final s = song.duration * t;
      final v = _waveAt(s);
      final y = waveRect.center.dy - v * waveRect.height * 0.45;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, wavePaint);
    canvas.restore();

    // ---- beat markers drop in during 45%..65%
    final beatPhaseReveal = ((reveal - 0.45) / 0.2).clamp(0.0, 1.0);
    if (beatPhaseReveal > 0) {
      final beatPaint = Paint()..color = kBrass.withValues(alpha: 0.35 * beatPhaseReveal);
      for (var i = 0; i < song.beats.length; i++) {
        final x = (song.beats[i] / song.duration) * w;
        final drop = 1 - Curves.elasticOut.transform(((beatPhaseReveal * song.beats.length) - i).clamp(0.0, 1.0));
        canvas.drawRect(Rect.fromLTWH(x, waveRect.height + 2, 1, 6 * (1 - drop)), beatPaint);
      }
    }

    // ---- chord bars snap in during 65%..100%
    final barReveal = ((reveal - 0.65) / 0.35).clamp(0.0, 1.0);
    for (var i = 0; i < song.bars.length; i++) {
      final bar = song.bars[i];
      final local = ((barReveal * song.bars.length) - i).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final scale = Curves.easeOutBack.transform(local);
      final x0 = (bar.start / song.duration) * w;
      final x1 = (bar.end / song.duration) * w;
      final rect = Rect.fromLTRB(x0 + 2, barsTop, x1 - 2, barsTop + barsHeight);
      final isCurrent = position >= bar.start && position < bar.end;
      final grow = isCurrent && playing ? 1.0 + 0.04 * (1 - beatPhase) : 1.0;
      final r = Rect.fromCenter(
        center: rect.center,
        width: rect.width * scale * grow,
        height: rect.height * scale * grow,
      );
      final color = switch (bar.band) {
        ConfidenceBand.sure => kSure,
        ConfidenceBand.unsure => kUnsure,
        ConfidenceBand.guessing => kGuessing,
      };
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()..color = (isCurrent ? kRaised : kSurface),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isCurrent ? 1.6 : 0.8
          ..color = color.withValues(alpha: isCurrent ? 0.9 : 0.45),
      );
      // confidence strip: solid / hatched / dotted, never colour alone
      _confidenceStrip(canvas, r, bar.band, color);
      // chord text
      var fontSize = isCurrent ? 22.0 : 18.0;
      late TextPainter tp;
      do {
        tp = TextPainter(
          text: TextSpan(
            text: bar.chord,
            style: TextStyle(
              color: kTextHigh.withValues(alpha: local),
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: r.width - 8);
        if (!tp.didExceedMaxLines) break;
        fontSize -= 1;
      } while (fontSize > 10);
      tp.paint(canvas, Offset(r.center.dx - tp.width / 2, r.center.dy - tp.height / 2 - 6));
    }

    // ---- beat pulse: ring expanding from the playhead, stronger on the downbeat
    if (playing && reveal >= 0.99) {
      final x = (position / song.duration) * w;
      final strength = isDownbeat ? 1.0 : 0.55;
      final radius = 6 + 26 * beatPhase * strength;
      canvas.drawCircle(
        Offset(x, barsTop + barsHeight / 2),
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = kBrass.withValues(alpha: (1 - beatPhase) * 0.35 * strength),
      );
    }

    // ---- playhead
    final px = (position / song.duration) * w;
    canvas.drawLine(
      Offset(px, 0),
      Offset(px, h),
      Paint()
        ..color = kBrass.withValues(alpha: 0.85)
        ..strokeWidth = 1.6,
    );
  }

  void _confidenceStrip(Canvas canvas, Rect r, ConfidenceBand band, Color color) {
    final stripRect = Rect.fromLTWH(r.left + 6, r.bottom - 8, r.width - 12, 3);
    switch (band) {
      case ConfidenceBand.sure:
        canvas.drawRect(stripRect, Paint()..color = color);
      case ConfidenceBand.unsure:
        for (var x = stripRect.left; x < stripRect.right; x += 5) {
          canvas.drawRect(Rect.fromLTWH(x, stripRect.top, 2.6, 3), Paint()..color = color);
        }
      case ConfidenceBand.guessing:
        for (var x = stripRect.left; x < stripRect.right; x += 5) {
          canvas.drawCircle(Offset(x + 1, stripRect.top + 1.5), 1.1, Paint()..color = color);
        }
    }
  }

  double _waveAt(double seconds) {
    // cheap deterministic stand-in for the waveform silhouette using the bar confidences and
    // beat grid; the real amplitude lives in the envelope that drives the strings.
    final beat = _nearestBeat(seconds);
    final d = (seconds - beat).abs();
    return (1 - (d / 0.16).clamp(0.0, 1.0)) * 0.8 + 0.12;
  }

  double _nearestBeat(double s) {
    var best = 0.0;
    var bestD = double.infinity;
    for (final b in song.beats) {
      final d = (b - s).abs();
      if (d < bestD) {
        bestD = d;
        best = b;
      }
    }
    return best;
  }

  @override
  bool shouldRepaint(covariant TimelinePainter old) =>
      old.position != position ||
      old.reveal != reveal ||
      old.beatPhase != beatPhase ||
      old.playing != playing ||
      old.isDownbeat != isDownbeat;
}
