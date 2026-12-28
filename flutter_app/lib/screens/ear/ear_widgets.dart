part of '../ear_screen.dart';

extension _EarWidgets on _EarScreenState {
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
                      ? () => _update(() {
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
                  onTap: () => _update(() => _showReview = !_showReview),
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
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final h = math.max(120.0, math.min(c.maxHeight, 320.0));
                    return Center(
                      child: SizedBox(
                        width: c.maxWidth,
                        height: h,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) {
                            const topPad = 14.0;
                            const bottomPad = 18.0;
                            final neckW = math.max(1.0, c.maxWidth - 18.0);
                            final neckH =
                                math.max(1.0, h - topPad - bottomPad);
                            final fret = (d.localPosition.dx / neckW * 13)
                                .floor()
                                .clamp(0, 12);
                            final string =
                                ((d.localPosition.dy - topPad) / (neckH / 5))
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
                              tapFret: _tapFret,
                              noteLabels: s.noteNames,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                if (q.kind == _Kind.note && q.options.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final option in q.options)
                        GestureDetector(
                          onTap: () => _answer(option),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: !answered
                                    ? kRule
                                    : option == q.answer
                                        ? kAccent
                                        : kRule,
                                width: answered && option == q.answer ? 1.5 : 1,
                              ),
                              color: !answered
                                  ? kPaper
                                  : option == q.answer
                                      ? kAccent.withValues(alpha: 0.14)
                                      : option == _picked
                                          ? kInk.withValues(alpha: 0.08)
                                          : kPaper,
                            ),
                            child: Text(
                              _answerAr(option),
                              style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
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
                ],
                const SizedBox(height: 8),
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
            ),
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
