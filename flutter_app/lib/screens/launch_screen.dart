import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';

import '../screens/song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Launch: the paper starts empty, six strings draw themselves one at a time like a guitar
/// being tuned, each one tightening and settling on its open pitch with a generated pluck.
/// Then the title writes itself and the sheet opens.
///
/// The sound is synthesised here (a plucked string: decaying harmonics), not a stock clip,
/// so each string's pitch is exactly its open string. Silent mode and reduced motion are
/// respected: with either, the drawing still happens but without sound or wobble.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen> with SingleTickerProviderStateMixin {
  static const _openMidi = [40, 45, 50, 55, 59, 64]; // E2 A2 D3 G3 B3 E4, thick to thin
  late final AnimationController _c;
  final List<AudioPlayer> _players = [];
  int _plucked = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))
      ..addStatusListener((st) {
        if (st == AnimationStatus.completed && !_finished) {
          _finished = true;
          widget.onDone();
        }
      });
    _c.forward();
    _startPlucks();
  }

  Future<void> _startPlucks() async {
    final reduce = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    for (var i = 0; i < 6; i++) {
      if (!mounted) return;
      setState(() => _plucked = i + 1);
      if (!reduce) {
        try {
          final player = AudioPlayer();
          _players.add(player);
          await player.play(BytesSource(_pluckWav(_openMidi[i])), volume: 0.35);
        } catch (_) {
          // silent mode, no audio device, or a platform that refuses: the drawing continues
        }
      }
      await Future<void>.delayed(Duration(milliseconds: reduce ? 120 : 430));
    }
  }

  /// A plucked string as a WAV: fundamental plus a few harmonics, exponential decay.
  Uint8List _pluckWav(int midi) {
    const sr = 22050;
    const seconds = 0.9;
    final n = (sr * seconds).round();
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12);
    final samples = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final env = math.exp(-3.2 * t);
      var v = 0.0;
      for (var h = 1; h <= 5; h++) {
        v += math.sin(2 * math.pi * f0 * h * t) / (h * h);
      }
      // a short attack click so it reads as a pluck rather than a beep
      final attack = math.min(1.0, t / 0.006);
      samples[i] = v * env * attack * 0.6;
    }
    final data = Int16List(n);
    for (var i = 0; i < n; i++) {
      data[i] = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    }
    final bytes = BytesBuilder();
    final byteRate = sr * 2;
    void str(String s) => bytes.add(s.codeUnits);
    void u32(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
    void u16(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF]);
    str('RIFF');
    u32(36 + n * 2);
    str('WAVEfmt ');
    u32(16);
    u16(1);
    u16(1);
    u32(sr);
    u32(byteRate);
    u16(2);
    u16(16);
    str('data');
    u32(n * 2);
    for (final s in data) {
      u16(s & 0xFFFF);
    }
    return bytes.toBytes();
  }

  @override
  void dispose() {
    for (final p in _players) {
      p.dispose();
    }
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Scaffold(
      backgroundColor: kPaper,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = reduce ? 1.0 : _c.value;
          return Directionality(
            textDirection: L10n.directionOf(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Spacer(flex: 2),
                  CustomPaint(
                    size: const Size(double.infinity, 150),
                    painter: _TuningStringsPainter(progress: t, plucked: _plucked, reduce: reduce),
                  ),
                  const SizedBox(height: 26),
                  _WritingTitle(progress: t),
                  const SizedBox(height: 8),
                  Text(
                    'دفتر العزف',
                    style: TextStyle(
                      fontFamily: 'PlexArabic',
                      fontSize: 12,
                      color: kInkSoft.withValues(alpha: (t * 1.4 - 0.4).clamp(0.0, 1.0)),
                    ),
                  ),
                  const Spacer(flex: 3),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WritingTitle extends StatelessWidget {
  const _WritingTitle({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    // the title is revealed left-to-right like a pencil stroke
    final p = ((progress - 0.45) / 0.5).clamp(0.0, 1.0);
    return ClipRect(
      child: Align(
        alignment: Alignment.centerRight,
        widthFactor: p,
        child: const Text(
          'أوتار',
          style: TextStyle(
            fontFamily: 'Amiri',
            fontWeight: FontWeight.w700,
            fontSize: 54,
            color: kInk,
          ),
        ),
      ),
    );
  }
}

class _TuningStringsPainter extends CustomPainter {
  _TuningStringsPainter({required this.progress, required this.plucked, required this.reduce});
  final double progress;
  final int plucked;
  final bool reduce;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 0.0;
    final right = size.width;
    final top = 10.0;
    final gap = (size.height - 20) / 5;
    for (var i = 0; i < 6; i++) {
      final y = top + i * gap;
      // each string draws itself, then tightens and settles
      final start = i * 0.12;
      final draw = ((progress - start) / 0.22).clamp(0.0, 1.0);
      if (draw <= 0) continue;
      final settle = ((progress - start - 0.1) / 0.3).clamp(0.0, 1.0);
      final wobble = reduce ? 0.0 : (1 - settle) * 6 * math.sin(settle * 30 + i);
      final path = Path();
      const segments = 30;
      for (var k = 0; k <= segments; k++) {
        final t = k / segments;
        final x = left + (right - left) * t * draw;
        final env = math.sin(math.pi * t);
        final dy = wobble * env * (i < plucked ? 1 : 0);
        if (k == 0) {
          path.moveTo(x, y + dy);
        } else {
          path.lineTo(x, y + dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8 + (5 - i) * 0.3
          ..color = kInk.withValues(alpha: 0.35 + 0.5 * draw),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TuningStringsPainter old) =>
      old.progress != progress || old.plucked != plucked;
}
