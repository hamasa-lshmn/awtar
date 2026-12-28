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
    final pos = position;
    final rev = reveal;
    final renderCache = _SongRenderCache.of(song);

    for (var b = 0; b < bars.length; b++) {
      final bar = bars[b];
      final x0 = left + b * slotW;
      final barReveal = ((rev - b * 0.06) / 0.4).clamp(0.0, 1.0);

      // bar number (cached TextPainter)
      final no = _SongRenderCache.text(
        value: '${bar.index}',
        fontFamily: 'TabMono',
        fontSize: 9,
        color: kInkSoft,
      );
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
        final labelColor = (byHand ? kAccent : kInk)
            .withValues(alpha: 0.12 + 0.88 * barReveal);
        labels.add(_SongRenderCache.text(
          value: shapeFor(part.chord, capo, key: song.key),
          fontFamily: 'Amiri',
          fontWeight: FontWeight.w700,
          fontSize: sheetChordSize,
          color: labelColor,
        ));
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
      // started, not the one whose range happens to contain the playhead.
      var currentPart = -1;
      final isCurrentBar = (pos >= bar.start && pos < bar.end) ||
          (identical(bar, song.bars.first) && pos < bar.start);
      if (isCurrentBar) {
        for (var i = 0; i < parts.length; i++) {
          if (pos >= parts[i].start) currentPart = i;
        }
        if (currentPart < 0) currentPart = 0;
      }
      for (var pi = 0; pi < parts.length; pi++) {
        final part = parts[pi];
        final px0 = starts[pi];
        final pw = widths[pi];
        final displayChord = shapeFor(part.chord, capo, key: song.key);
        final byHand = corrected.contains('${bar.index}:$pi');
        var chord = labels[pi];
        if (chord.width > pw - 2) {
          final labelColor = (byHand ? kAccent : kInk)
              .withValues(alpha: 0.12 + 0.88 * barReveal);
          chord = _SongRenderCache.text(
            value: displayChord,
            fontFamily: 'Amiri',
            fontWeight: FontWeight.w700,
            fontSize: math.max(7.0, sheetChordSize * (pw - 2) / chord.width),
            color: labelColor,
          );
        }
        final cx = px0 + (pw - chord.width) / 2;
        final cy = bandTop + (bandH - chord.height) / 2;
        chord.paint(canvas, Offset(cx, cy));

        if (overrideOn) {
          final deg0 = part.degree ?? bar.degree;
          final mark = deg0 != null ? '$deg0' : '✳';
          final deg = _SongRenderCache.text(
            value: mark,
            fontFamily: deg0 != null ? 'TabMono' : 'PlexArabic',
            fontSize: 9,
            color: kAccent.withValues(alpha: 0.35 + 0.65 * barReveal),
          );
          final beside = pw > chord.width + 12;
          final fallbackX = math.max(
            px0 + 1,
            math.min(cx + chord.width - deg.width - 2, px0 + pw - deg.width - 3),
          );
          deg.paint(
            canvas,
            beside ? Offset(cx + chord.width + 3, cy + 3) : Offset(fallbackX, cy - 7),
          );
        }

        if (capo > 0) {
          final sounding = _SongRenderCache.text(
            value: spellChordForKey(part.chord, song.key),
            fontFamily: 'PlexArabic',
            fontSize: 9,
            color: kInkSoft.withValues(alpha: 0.85),
          );
          sounding.paint(
            canvas,
            Offset(cx + (chord.width - sounding.width) / 2, cy + chord.height - 2),
          );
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
        if (pi == currentPart || (isTapped && pi == 0)) {
          _pencilCircle(
            canvas,
            Rect.fromLTWH(cx - 6, cy - 4, chord.width + 12, chord.height + 6),
          );
        }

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

    // the tab read from the audio, on the same grid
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
      const minGap = 10.5;
      final byBar = <int, List<MelodyTabNote>>{};
      for (final n in tab!.notes) {
        var idx = song.barIndexAt(n.start);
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
          final crowded = cannotFit && i > 0 && (offsets[i] - offsets[i - 1]).abs() < minGap;
          final label = _SongRenderCache.text(
            value: '${n.fret}',
            fontFamily: 'TabMono',
            fontSize: 8.5,
            color: n.onsetCertain
                ? kInk.withValues(alpha: 0.85)
                : kInkSoft.withValues(alpha: 0.9),
          );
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

    // beat marks just above the rule, O(1) per bar via pre-indexed beatsByBar
    final stampReveal = ((rev - 0.45) / 0.3).clamp(0.0, 1.0);
    if (stampReveal > 0) {
      for (var b = 0; b < bars.length; b++) {
        final barIdx = rowStart + b;
        if (barIdx >= renderCache.beatsByBar.length) continue;
        final bar = bars[b];
        final barBeats = renderCache.beatsByBar[barIdx];
        final span = math.max(0.05, bar.end - bar.start);
        for (final beat in barBeats) {
          final local =
              ((stampReveal * song.beats.length) - beat.index).clamp(0.0, 1.0);
          if (local <= 0) continue;
          final bx = left + b * slotW + ((beat.time - bar.start) / span) * slotW;
          final h = 7 * Curves.easeOutBack.transform(local);
          canvas.drawLine(
            Offset(bx, ruleY - 2),
            Offset(bx, ruleY - 2 - h),
            Paint()
              ..strokeWidth = (beat.index % 4 == 0) ? 1.4 : 0.9
              ..color = kInk.withValues(alpha: 0.5 * local),
          );
        }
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

    // playhead: a pencil line down the current bar, O(log N) binary search
    final currentIdx = song.barIndexAt(pos);
    if (currentIdx >= rowStart && currentIdx < rowStart + bars.length) {
      final bar = song.bars[currentIdx];
      final span = math.max(0.05, bar.end - bar.start);
      final frac = ((pos - bar.start) / span).clamp(0.0, 1.0);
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
