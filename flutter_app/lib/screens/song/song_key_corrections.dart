part of '../song_screen.dart';

extension _SongKeyAndCorrections on _SongScreenState {
  // ---------------------------------------------------------------- key / maqam override

  List<Mode> get _allModes => [
        for (final s in scales) Mode.fromScale(s),
        for (final m in _maqamat ?? const <Map<String, dynamic>>[])
          Mode.fromMaqam(m),
      ];

  Mode? _modeById(String id) {
    for (final m in _allModes) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> _loadMaqamData() async {
    if (_maqamat != null) return;
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      _maqamat = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      _maqamat = const [];
    }
  }

  /// A stored correction that cannot be read is not a reason to lose the chart: the song opens
  /// with the analysis' own chords and the player can correct them again.
  Future<void> _safeRestore() async {
    try {
      await _restoreCorrections();
    } catch (_) {
      // keep the analysis as it came
    }
  }

  /// The screenshot starts: practice on, the loop set, and for one of them a corrected chord with
  /// the picker open on it. Never reached by a player.
  Future<void> _runStartHooks() async {
    if (!widget.openPracticeOnStart) return;
    // a screenshot hook is a convenience: it must never be the reason the sheet fails to open
    try {
      await _setPractice(true);
      // the correction and the picker come first: on the web build the audio call can stop the
      // rest of this hook, and the still has to show the picker
      if (widget.openChordPickerOnStart && mounted) {
        await _correctChord(1, 0, 'G7');
        if (mounted) await _showChordPicker(1, 0);
      }
      await _setSpeed(0.75);
    } catch (_) {
      // keep the screen
    }
  }

  SongAnalysis? _computeDisplay(
    SongAnalysis? raw,
    ChordCorrections corrections,
    KeyOverride? override,
  ) {
    if (raw == null || override == null) return null;
    final mode = _modeById(override.modeId);
    if (mode == null) return null;
    final overridden =
        _applyKeyTo(raw, mode, override.root, correct: override.correct);
    return corrections.apply(overridden);
  }

  /// Bring back the chords the player corrected for this file, before anything draws the chart.
  Future<void> _restoreCorrections() async {
    final raw = _rawSong;
    if (raw == null) return;
    final id = ChordCorrectionStore.keyFor(
      audioPath: widget.audioPath,
      title: raw.title,
      duration: raw.duration,
    );
    final corrections = await ChordCorrectionStore.load(id);
    if (!mounted) return;
    _update(() {
      _correctionId = id;
      _corrections = corrections;
      _song = corrections.apply(raw);
      _display = _computeDisplay(raw, corrections, _keyOverride);
    });
  }

  /// One chord changed by hand, or put back to what the analysis said when [chord] is null.
  Future<void> _correctChord(int bar, int part, String? chord) async {
    final raw = _rawSong;
    if (raw == null || bar < 0 || bar >= raw.bars.length) return;
    // the bar's own number is what the sheet and the storage both key on
    final number = raw.bars[bar].index;
    final next = _corrections.withChord(number, part, chord);
    _update(() {
      _corrections = next;
      _song = next.apply(raw);
      _display = _computeDisplay(raw, next, _keyOverride);
    });
    _refreshClockSnapshot();
    final id = _correctionId;
    if (id != null) await ChordCorrectionStore.save(id, next);
  }

  static const List<String> _customRoots = [
    'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B',
  ];
  static const List<String> _customQualities = [
    '', 'm', '7', 'maj7', 'm7', 'dim', 'aug', 'sus2', 'sus4',
  ];

  /// The picker: the analysis' own chord, the key's own chords, a full custom root+quality builder,
  /// and the way back.
  Future<void> _showChordPicker(int barIndex, int partIndex) async {
    final visibleSong = _display ?? _song;
    if (visibleSong == null || barIndex < 0 || barIndex >= visibleSong.bars.length) return;
    final bar = visibleSong.bars[barIndex];
    final parts = bar.parts;
    if (partIndex < 0 || partIndex >= parts.length) return;
    final current = parts[partIndex].chord;
    final analysed = (_rawSong != null && barIndex < _rawSong!.bars.length)
        ? _rawSong!.bars[barIndex].parts.elementAtOrNull(partIndex)?.chord ?? current
        : current;
    final choices = [
      if (current != analysed) current,
      ...chordChoices(current: analysed, key: visibleSong.key),
    ];
    final corrected = _corrections.isCorrected(bar.index, partIndex);

    var customRoot = 'C';
    var customQual = '';
    for (final r in _customRoots.reversed) {
      if (current.startsWith(r)) {
        customRoot = r;
        final rest = current.substring(r.length).split('/').first;
        if (_customQualities.contains(rest)) customQual = rest;
        break;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kPaper,
      shape: const RoundedRectangleBorder(),
      builder: (sheetContext) {
        final s = L10n.of(sheetContext);
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final customChord = '$customRoot$customQual';
            return Directionality(
              textDirection: L10n.directionOf(sheetContext),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.sheetBarChord(bar.index),
                        style: TextStyle(
                            fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 20, color: kInk)),
                    const SizedBox(height: 2),
                    Text(s.sheetAnalysisSaid(analysed),
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final choice in choices)
                          GestureDetector(
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _correctChord(barIndex, partIndex,
                                  choice == analysed && !corrected ? null : choice);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: choice == current ? kAccent : kRule,
                                    width: choice == current ? 1.4 : 1),
                              ),
                              child: Text(choice,
                                  style: TextStyle(
                                      fontFamily: 'Amiri',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 18,
                                      color: choice == current ? kAccent : kInk)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(s.sheetCustomChord,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10.5, color: kInkSoft)),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final r in _customRoots)
                            GestureDetector(
                              onTap: () => setSheetState(() => customRoot = r),
                              child: Container(
                                margin: const EdgeInsetsDirectional.only(end: 5),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: customRoot == r ? kAccent : kRule,
                                    width: customRoot == r ? 1.4 : 1,
                                  ),
                                ),
                                child: Text(
                                  r,
                                  style: TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 11,
                                    color: customRoot == r ? kAccent : kInk,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final q in _customQualities)
                                  GestureDetector(
                                    onTap: () => setSheetState(() => customQual = q),
                                    child: Container(
                                      margin: const EdgeInsetsDirectional.only(end: 5),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: customQual == q ? kAccent : kRule,
                                          width: customQual == q ? 1.4 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        q.isEmpty ? 'maj' : q,
                                        style: TextStyle(
                                          fontFamily: 'TabMono',
                                          fontSize: 10.5,
                                          color: customQual == q ? kAccent : kInk,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _correctChord(barIndex, partIndex, customChord);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: kInk,
                              border: Border.all(color: kInk),
                            ),
                            child: Text(
                              '${s.sheetApplyChord} $customChord',
                              style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 11,
                                color: kPaper,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (corrected) ...[
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _correctChord(barIndex, partIndex, null);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(border: Border.all(color: kRule)),
                          child: Text(s.sheetBackToAnalysis,
                              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInk)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Bring back the key this song was last read in, if the player set one.
  Future<void> _restoreKey() async {
    final song = _song;
    final raw = _rawSong;
    if (song == null || raw == null) return;
    final detected = DetectedKey.parse(raw.key);
    await _loadMaqamData();
    final stored = widget.initialKey ?? await SongKeyStore.load(raw);
    final mode = stored == null ? null : _modeById(stored.modeId);
    if (!mounted) return;
    _update(() {
      _detected = detected;
      if (stored != null && mode != null) {
        _keyOverride = stored;
        _display = _computeDisplay(raw, _corrections, stored);
      }
    });
    if (widget.openKeySheetOnStart) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted) await _chooseKey();
    }
  }

  /// The same song, renamed through the chosen mode (see [applyKeyToSong]).
  SongAnalysis _applyKeyTo(SongAnalysis song, Mode mode, int root,
          {bool correct = false}) =>
      applyKeyToSong(song, mode, root, correct: correct);

  Future<void> _chooseKey() async {
    final song = _song;
    final raw = _rawSong ?? song;
    final detected =
        _detected ?? (raw == null ? null : DetectedKey.parse(raw.key));
    if (song == null || raw == null || detected == null) return;
    await _loadMaqamData();
    if (!mounted) return;
    final choice = await showKeySheet(
      context,
      detected: detected,
      chords: [for (final b in song.bars) b.chord],
      current: _keyOverride,
    );
    if (choice == null || !mounted) return;
    final chosen = choice.override;
    if (chosen == null) {
      _update(() {
        _keyOverride = null;
        _display = null;
      });
      _refreshClockSnapshot();
      await SongKeyStore.save(raw, null);
      return;
    }
    final mode = _modeById(chosen.modeId);
    if (mode == null) return;
    _update(() {
      _keyOverride = chosen;
      _display = _computeDisplay(raw, _corrections, chosen);
    });
    _refreshClockSnapshot();
    await SongKeyStore.save(raw, chosen);
  }

}
