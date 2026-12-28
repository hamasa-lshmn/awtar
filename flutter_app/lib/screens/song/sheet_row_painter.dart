part of '../song_screen.dart';

extension _SheetRowPainter on SheetPainter {
  void _paintRow(Canvas canvas, List<Bar> bars, int rowStart, _SheetMetrics m,
      double width) {
    const left = _SheetMetrics.left;
    final right = width - left;
    const top = _SheetMetrics.top;
    const barNoH = _SheetMetrics.barNoH;
    final slotW = m.slotW;
    final sheetChordSize = m.chordSize;
    final ruleY = m.rowH - 18;
    final overrideOn = bars.any((b) => b.degree != null);
    final tabH = tab == null ? 0.0 : _SheetMetrics.tabH;
    const bandTop = top + barNoH;
    final bandH = math.max(24.0, ruleY - bandTop - 10 - tabH);

    for (var b = 0; b < bars.length; b++) {
      final bar = bars[b];
      final x0 = left + b * slotW;
      final barReveal = ((reveal - b * 0.06) / 0.4).clamp(0.0, 1.0);

      // bar number
      final no = TextPainter(
        text: TextSpan(
          text: '${bar.index}',
          style: TextStyle(
              fontFamily: 'TabMono', fontSize: 9, color: kInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      no.paint(canvas, Offset(x0 + 2, top));

      // The row above the bars is bar numbers and nothing else: two bare numbers on one line read
      // as two bar numbers. The degree is printed beside the chord it belongs to, below.

      // the chords of this bar, all at the sheet's one type size. On a single line the tab is
      // the chart: a chord name guessed from one note at a time would be noise, so it is not drawn.
      if (tab != null) {
        canvas.drawLine(
          Offset(x0 + slotW - 1, bandTop),
          Offset(x0 + slotW - 1, ruleY),
          Paint()
            ..strokeWidth = 0.9
            ..color = kInk.withValues(alpha: 0.35),
        );
        continue;
      }
      // Two adjacent slices of the same chord are one chord on the sheet, whichever stage put them
      // there: a re-cut bar that spans two bars of Am7 must not print Am7 twice.
      final parts = SheetPainter._sameChordMerged(bar.parts);
      final barSpan = math.max(0.05, bar.end - bar.start);
      // Lay the bar's chords out inside its own cell. Each chord's width follows its share of the
      // bar, but never less than its own name needs: the shortfall comes out of the longest part,
      // so a chord that sounds for a fifth of a bar is still readable and the divider between two
      // chords stays close to where the harmony actually moved. A chord can never spill past the
      // bar line into a cell of its own.
      final labels = <TextPainter>[];
      final widths = <double>[];
      final starts = <double>[];
      final mins = <double>[];
      final props = <double>[];
      var sumMin = 0.0;
      var sumExtra = 0.0;
      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final byHand = corrected.contains('${bar.index}:$pi');
        labels.add(TextPainter(
          text: TextSpan(
            text: shapeFor(part.chord, capo),
            style: TextStyle(
              fontFamily: 'Amiri',
              fontWeight: FontWeight.w700,
              fontSize: sheetChordSize,
              color: byHand
                  ? kAccent.withValues(alpha: 0.12 + 0.88 * barReveal)
                  : kInk.withValues(alpha: 0.12 + 0.88 * barReveal),
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout());
        final f0 = ((part.start - bar.start) / barSpan).clamp(0.0, 1.0);
        final f1 = ((part.end - bar.start) / barSpan).clamp(0.0, 1.0);
        final minW = labels[pi].width + 6;
        final prop = (f1 - f0) * slotW;
        mins.add(minW);
        props.add(prop);
        sumMin += minW;
        sumExtra += math.max(0.0, prop - minW);
      }
      for (var pi = 0; pi < parts.length; pi++) {
        final spare = slotW - sumMin;
        if (spare > 0 && sumExtra > 0) {
          final extra = math.max(0.0, props[pi] - mins[pi]);
          widths.add(mins[pi] + extra * spare / sumExtra);
        } else if (spare > 0) {
          widths.add(mins[pi] + spare / parts.length);
        } else {
          widths.add(props[pi]);
        }
        starts.add(pi == 0 ? x0 : starts[pi - 1] + widths[pi - 1]);
      }

      // Which chord is sounding right now, decided once for the bar: the last part that has
      // started, not the one whose range happens to contain the playhead. A part with a gap after
      // it (or a boundary the floats land beside) used to leave the playhead on no chord at all,
      // and the pen circle skipped those chords while the music kept playing.
      var currentPart = -1;
      // the bar the playhead is in, and only that one: the first bar also counts before its own
      // start, because a chart rarely begins at exactly zero
      final isCurrentBar = (position >= bar.start && position < bar.end) ||
          (identical(bar, song.bars.first) && position < bar.start);
      if (isCurrentBar) {
        for (var i = 0; i < parts.length; i++) {
          if (position >= parts[i].start) currentPart = i;
        }
        if (currentPart < 0) currentPart = 0;
      }
      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final px0 = starts[pi];
        final pw = widths[pi];
        final displayChord = shapeFor(part.chord, capo);
        final byHand = corrected.contains('${bar.index}:$pi');
        var chord = labels[pi];
        if (chord.width > pw - 2) {
          // only when the bar is too full for the sheet's one type size: shrink this label to fit
          chord = TextPainter(
            text: TextSpan(
              text: displayChord,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: math.max(7.0, sheetChordSize * (pw - 2) / chord.width),
                color: byHand
                    ? kAccent.withValues(alpha: 0.12 + 0.88 * barReveal)
                    : kInk.withValues(alpha: 0.12 + 0.88 * barReveal),
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
        }
        final cx = px0 + (pw - chord.width) / 2;
        final cy = bandTop + (bandH - chord.height) / 2;
        chord.paint(canvas, Offset(cx, cy));

        // The chosen key, said where it applies: a degree numeral beside the chord it describes,
        // or a mark for a chord that is not in the mode at all. Without the mark the header would
        // claim C minor over chords that do not belong to it.
        if (overrideOn) {
          final deg0 = part.degree ?? bar.degree;
          final mark = deg0 != null ? '$deg0' : '✳';
          final deg = TextPainter(
            text: TextSpan(
              text: mark,
              style: TextStyle(
                fontFamily: deg0 != null ? 'TabMono' : 'PlexArabic',
                fontSize: 9,
                color: kAccent.withValues(alpha: 0.35 + 0.65 * barReveal),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          // beside the chord when the cell has room, otherwise just above its top corner: a
          // squeezed bar must still say whether its chord is in the mode
          final beside = pw > chord.width + 12;
          // never on the bar line: the mark sits inside the cell it belongs to
          final fallbackX =
              math.max(px0 + 1, math.min(cx + chord.width - deg.width - 2, px0 + pw - deg.width - 3));
          deg.paint(canvas,
              beside ? Offset(cx + chord.width + 3, cy + 3) : Offset(fallbackX, cy - 7));
        }

        if (capo > 0) {
          final sounding = TextPainter(
            text: TextSpan(
              text: part.chord,
              style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 9,
                  color: kInkSoft.withValues(alpha: 0.85)),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          sounding.paint(
              canvas,
              Offset(cx + (chord.width - sounding.width) / 2,
                  cy + chord.height - 2));
        }

        // confidence underline under the chord, where there is room for it to mean something
        final markW = math.min(chord.width, pw - 10);
        final markX = cx + (chord.width - markW) / 2;
        final markY = cy + chord.height + 2;
        final band = part.confidence >= 0.62
            ? ConfidenceBand.sure
            : part.confidence >= 0.42
                ? ConfidenceBand.unsure
                : ConfidenceBand.guessing;
        if (byHand) {
          // a pen tick beside it: the chord is the player's, not the analysis', and it says so
          // without relying on colour
          final pen = Paint()
            ..color = kAccent.withValues(alpha: 0.25 + 0.75 * barReveal)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round;
          final tx = math.max(px0 + 3, cx - 8);
          canvas.drawLine(Offset(tx, cy + 2), Offset(tx + 4, cy + 6), pen);
          canvas.drawLine(Offset(tx + 4, cy + 6), Offset(tx + 11, cy - 3), pen);
        } else if (pw >= 34) {
          _confidenceMark(canvas, Offset(markX, markY), markW, band, barReveal);
        }

        // hand-drawn circle around the chord being played, or the one just tapped
        final isTapped = bar.index - 1 == tappedBar;
        // the circle marks the chord the playhead is on, playing or not: a paused sheet still
        // shows where you are
        if (pi == currentPart || (isTapped && pi == 0)) {
          _pencilCircle(
              canvas,
              Rect.fromLTWH(
                  cx - 6, cy - 4, chord.width + 12, chord.height + 6));
        }

        // a hairline between two chords of the same bar, so the split is visible even in ink
        if (pi > 0) {
          canvas.drawLine(
            Offset(px0, bandTop),
            Offset(px0, ruleY),
            Paint()
              ..strokeWidth = 0.6
              ..color = kInk.withValues(alpha: 0.18),
          );
        }
      }

      // barline
      canvas.drawLine(
        Offset(x0 + slotW - 1, bandTop),
        Offset(x0 + slotW - 1, ruleY),
        Paint()
          ..strokeWidth = 0.9
          ..color = kInk.withValues(alpha: 0.35),
      );
    }

    // the tab read from the audio, on the same grid: six lines, one number per note, the string
    // given by the line it sits on, and a stem wherever a number had to move so two notes close
    // together still read as two notes on two strings
    if (tab != null) {
      final tabTop = bandTop + (bandH - 35) / 2 + 6;
      for (var i = 0; i < 6; i++) {
        canvas.drawLine(
          Offset(left, tabTop + i * 7),
          Offset(right, tabTop + i * 7),
          Paint()
            ..strokeWidth = 0.5
            ..color = kInk.withValues(alpha: 0.20),
        );
      }
      // Notes grouped by the bar they belong to, so each bar's notes can be laid out inside its
      // own slot. A bar whose notes land within a few pixels of each other (a pickup, or a fast
      // run) spreads them evenly across the bar instead of stacking them on the bar line, where
      // they collided with the bar number and with each other.
      const minGap = 10.5;
      final byBar = <int, List<MelodyTabNote>>{};
      for (final n in tab!.notes) {
        var idx = song.bars.indexWhere((b) => n.start >= b.start && n.start < b.end);
        if (idx < 0 && song.bars.isNotEmpty && n.start < song.bars.first.start) idx = 0;
        if (idx < 0) continue;
        if (idx < rowStart || idx >= rowStart + bars.length) continue;
        byBar.putIfAbsent(idx, () => <MelodyTabNote>[]).add(n);
      }
      for (final entry in byBar.entries) {
        final idx = entry.key;
        final notes = entry.value;
        final bar = song.bars[idx];
        final barLeft = left + (idx - rowStart) * slotW;
        final offsets = <double>[];
        for (final n in notes) {
          var frac = ((n.start - bar.start) / (bar.end - bar.start)).clamp(0.0, 1.0);
          final pickup = n.start < song.bars.first.start;
          if (pickup) {
            final earliest = tab!.notes.first.start;
            final span = math.max(0.001, song.bars.first.start - earliest);
            frac = 0.06 + 0.24 * ((n.start - earliest) / span).clamp(0.0, 1.0);
          }
          offsets.add(frac * slotW);
        }
        var tight = false;
        for (var i = 1; i < offsets.length; i++) {
          if (offsets[i] - offsets[i - 1] < minGap) tight = true;
        }
        final cannotFit = notes.length * minGap > slotW - 8;
        if (tight && !cannotFit) {
          final step = (slotW - 8) / notes.length;
          for (var i = 0; i < offsets.length; i++) {
            offsets[i] = 4 + (i + 0.5) * step;
          }
        }
        for (var i = 0; i < notes.length; i++) {
          final n = notes[i];
          final x = barLeft + offsets[i];
          final y = tabTop + n.string * 7;
          // only when even spreading still cannot separate them: lift alternate notes and stem them
          final crowded = cannotFit && i > 0 && (offsets[i] - offsets[i - 1]).abs() < minGap;
          final label = TextPainter(
            text: TextSpan(
              text: '${n.fret}',
              style: TextStyle(
                fontFamily: 'TabMono',
                fontSize: 8.5,
                color: n.onsetCertain
                    ? kInk.withValues(alpha: 0.85)
                    : kInkSoft.withValues(alpha: 0.9),
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          final tx = x - label.width / 2;
          final ty = crowded ? y - 15 : y - 9;
          if (crowded) {
            canvas.drawLine(
              Offset(x, ty + label.height),
              Offset(x, y),
              Paint()
                ..strokeWidth = 0.5
                ..color = kInk.withValues(alpha: 0.45),
            );
          }
          label.paint(canvas, Offset(tx, ty));
          if (!n.onsetCertain) {
            // an open circle around the number: this note is there, but nothing in the recording
            // says exactly where it starts, so it does not look like the notes that do
            canvas.drawCircle(
              Offset(x, ty + label.height / 2),
              label.width / 2 + 3.2,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.3
                ..color = kAccent,
            );
          }
        }
      }
    }

    // beat marks just above the rule, for the beats that fall in this system
    final stampReveal = ((reveal - 0.45) / 0.3).clamp(0.0, 1.0);
    if (stampReveal > 0) {
      for (var i = 0; i < song.beats.length; i++) {
        final t = song.beats[i];
        final idx = song.bars.indexWhere((b) => t >= b.start && t < b.end);
        if (idx < rowStart || idx >= rowStart + bars.length) continue;
        final local = ((stampReveal * song.beats.length) - i).clamp(0.0, 1.0);
        if (local <= 0) continue;
        final bar = song.bars[idx];
        final bx = left +
            (idx - rowStart) * slotW +
            ((t - bar.start) / (bar.end - bar.start)) * slotW;
        final h = 7 * Curves.easeOutBack.transform(local);
        canvas.drawLine(
          Offset(bx, ruleY - 2),
          Offset(bx, ruleY - 2 - h),
          Paint()
            ..strokeWidth = (i % 4 == 0) ? 1.4 : 0.9
            ..color = kInk.withValues(alpha: 0.5 * local),
        );
      }
    }

    // system rule
    canvas.drawLine(
      Offset(left, ruleY),
      Offset(right, ruleY),
      Paint()
        ..strokeWidth = 1.1
        ..color = kInk.withValues(alpha: 0.5),
    );

    // playhead: a pencil line down the current bar, when it is in this system
    final currentIdx =
        song.bars.indexWhere((b) => position >= b.start && position < b.end);
    if (currentIdx >= rowStart && currentIdx < rowStart + bars.length) {
      final bar = song.bars[currentIdx];
      final frac =
          ((position - bar.start) / (bar.end - bar.start)).clamp(0.0, 1.0);
      final x = left + (currentIdx - rowStart) * slotW + frac * slotW;
      canvas.drawLine(
        Offset(x, top),
        Offset(x, ruleY),
        Paint()
          ..strokeWidth = 1.4
          ..color = kAccent.withValues(alpha: 0.85),
      );
    }
  }
}
