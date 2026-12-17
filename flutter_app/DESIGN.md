# DESIGN.md — أوتار (Flutter, native Android)

Approved direction: **night rehearsal, warm brass.** Deep charcoal-green ground, one brass accent,
paper only where the tab is. Motion is the product: every animation is driven by audio position or
a user gesture, never by a timer.

## Tokens

```dart
// ground and surfaces
static const ground   = Color(0xFF10140F);
static const surface  = Color(0xFF171C15);
static const raised   = Color(0xFF1F261C);
static const line     = Color(0x29E2A33C);   // rgba(226,163,60,.16)

// accent — the only one
static const brass     = Color(0xFFE2A33C);
static const brassDeep = Color(0xFFA9761F);  // pressed / active
static const paper     = Color(0xFFF7F0E2);  // tab surface only

// text
static const textHigh = Color(0xFFF2EDE3);
static const textMid  = Color(0xFFA9A79B);
static const textLow  = Color(0xFF6F7268);

// semantic — confidence, always paired with a shape or a motion, never colour alone
static const sure     = Color(0xFF8FA86B);   // solid strip, still
static const unsure   = Color(0xFFC9A227);   // hatched strip, shimmer
static const guessing = Color(0xFFB4552F);   // dotted strip, visible pulse
```

Confidence is encoded three ways at once: colour, strip pattern (solid / hatched / dotted), and
motion (still / shimmer / pulse). A colour-blind user still reads it.

## Type

| Role | Family | Why |
| --- | --- | --- |
| Display (Arabic) | **Alexandria** 400/600/700 | Arabic-first geometric sans with real weights; the app's voice |
| Body | **IBM Plex Sans Arabic** 400/500/600 | Arabic + Latin body, tall x-height, comfortable at 14–16 sp |
| Tab | **JetBrains Mono** 400/700 | tab must be monospaced, bar numbers and BPM too |

Verify before shipping: every weight used must be bundled in `assets/fonts/` and rendered once on a
device (no `fontFamilyFallback` surprises). Latin numerals inside Arabic text stay Latin and are
wrapped in the mono face so bidi does not reorder them.

Scale (sp): 11 · 13 · 15 · 18 · 22 · 28 · 36 · 52 (tuner note letter) · 72 (hero chord).
Line height: 1.55 body, 1.15 display. Letter spacing: 0 display, +0.02 tab.

## Spacing, radius, elevation

4 · 8 · 12 · 16 · 24 · 32 · 48 · 72 dp. Radius 6 (chips, bars) · 12 (sheets, cards) · 20 (sheets
that slide up) · full (pills). No drop shadows except the bottom sheet (`BoxShadow(blurRadius: 40,
color: Color(0x66000000))`); depth elsewhere comes from surface steps.

## Motion

Global curves:

```dart
static const easeOut = Cubic(0.22, 0.8, 0.2, 1);
static const springCubic = Cubic(0.2, 1.08, 0.3, 1);
// JS-style spring used for dots, sheets and the needle:
// stiffness 210, damping 26, mass 1 → SpringSimulation
```

All timing reads `AudioContext`-equivalent position: `player.position` / the analysis progress
stream. No `Future.delayed` driving a visual.

### The nine

1. **Living string.** A 1-pixel-per-voice polyline across the hero, six lines, thickness 0.6 dp
   (treble) → 1.6 dp (bass). Amplitude = RMS envelope of the actual signal, per-string offset by the
   note's pitch class. 60 Hz sampling, `CustomPainter` with `shouldRepaint` on the envelope only.
2. **Record button breathing.** Outer ring scale 1.0 → 1.06 and brass alpha .35 → .65 with mic RMS,
   spring smoothing (k=210, d=26). Stops dead when the mic is silent.
3. **Analysis progress.** Three phases on one timeline: waveform draws left-to-right (0–45%), beat
   markers drop onto it with a 120 ms spring bounce (45–65%), chord blocks snap into their bars with
   `springCubic` 260 ms staggered 40 ms (65–100%). Progress values come from the real pipeline.
4. **Playback.** A playhead line tracks `player.position` every frame; the current chord scales
   1.0 → 1.12 with a spring; a beat pulse ring expands from the playhead, alpha 0.22 on beats and
   0.38 on the downbeat, 180 ms.
5. **Fretboard dots.** Each note is a dot; on chord change every dot animates to its new fret with
   the spring (k=210, d=26, ~340 ms), staggered 18 ms by string so it reads as a hand moving, not a
   snap.
6. **Tab note light.** When a note sounds, its cell goes `paper` with a brass glow for 90 ms, then a
   trail fades over 420 ms. The tab itself never scrolls or reflows — only the cell's paint changes.
7. **Confidence.** Sure bars: no motion. Unsure: a 1.6 s shimmer sweeping the strip, alpha 0.10 →
   0.24. Guessing: a 1.2 s pulse. Capped at 3 flashes/second across the whole screen.
8. **Tuner string.** One string across the screen. Out of tune: it wobbles at the beat frequency
   between the played pitch and the target (±18 dp), amplitude scaled by cents error. In tune: the
   wobble collapses into a clean standing wave (two fixed antinodes) with a single 240 ms settle,
   plus `HapticFeedback.mediumImpact()` once on entering tune.
9. **Hero transition.** Library card → song screen: the card's rect morphs into the hero header with
   `springCubic` 380 ms; the sheet behind slides up with the spring. Drag to loop: a brass range
   handle that stretches with a spring and snaps to the bar grid. Pinch to zoom: the timeline scale
   follows the gesture with a spring release back into the nearest zoom step.

### Reduced motion

One 120 ms fade replaces every animation above, except the tab note light, which stays (it is
information, not decoration) but loses the trail. Detected from
`MediaQuery.disableAnimations` and a Settings switch.

### Performance budget

60 fps on a mid-range Android phone. If the frame budget is missed for 2 s (rolling mean > 18 ms),
step down: drop the string to 3 lines, halve the trail length, disable the shimmer. Visuals pause
when the app is backgrounded (`AppLifecycleState.paused`).

## Screens (first APK: the song screen only)

Song screen, top to bottom: hero with the living string and the current chord; timeline strip of
bars with confidence strips; fretboard with springing dots; tab in `paper` with the note light;
transport (play/pause, loop range, tempo) on the bottom bar. Demo clip only — no file picking yet.

Empty, loading (three-phase), playing, paused, unsure, error, offline, and reduced-motion states are
all designed before the screen is called done.

## Microcopy

Egyptian Arabic, plain, no filler, uncertainty named before the result. Examples: «اضغط واسمح
للميكروفون، واضرب الوتر.» · «الإيقاع مش ثابت — البارات تقريبية.» · «الكورد ده مش متأكد منه، دوس
تسمعه.» · «التاب من الصوت نقطة بداية، مش إجابة.» · «١٦ بار ثقتها ضعيفة.»
