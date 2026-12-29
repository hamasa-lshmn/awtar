part of '../song_screen.dart';

/// High-frequency playback clock notified 60-120x/sec while audio plays.
///
/// Driving `SheetPainter`, `_SeekPainter`, and `_MicMark` directly from this
/// listenable avoids calling `setState()` on the entire `SongScreen` every frame,
/// while coarse `ValueNotifier`s (`chordUnderCursor`, `footerClock`) only rebuild
/// the chord diagram and timestamp when a chord, bar, or second actually changes.
class _PlaybackClock extends ChangeNotifier {
  double position = 0;
  double rms = 0;
  double centroid = 0;
  double kick = 0;
  double beatPhase = 0;
  bool isDownbeat = false;
  int fps = 0;

  final ValueNotifier<({String shape, String sounding})> chordUnderCursor =
      ValueNotifier<({String shape, String sounding})>((shape: 'C', sounding: 'C'));

  final ValueNotifier<({int seconds, int barNumber, int fps})> footerClock =
      ValueNotifier<({int seconds, int barNumber, int fps})>(
          (seconds: 0, barNumber: 0, fps: 0));

  void notify() => notifyListeners();

  @override
  void dispose() {
    chordUnderCursor.dispose();
    footerClock.dispose();
    super.dispose();
  }
}

extension _SongPlayback on _SongScreenState {
  Future<void> _toggle() async {
    if (_playing) {
      await _player.pause();
      _syncTicker(false);
      if (mounted) _update(() => _playing = false);
      return;
    }
    final path = widget.audioPath;
    final source =
        path == null ? AssetSource('demo/demo.m4a') : DeviceFileSource(path);
    if (!_started) {
      await _player.play(source,
          position: Duration(milliseconds: (_position * 1000).round()));
      _started = true;
    } else {
      await _player.resume();
    }
    try {
      await _player.setPlaybackRate(_speed);
    } catch (_) {
      // a player that refuses a rate must not break the screen
    }
    _syncTicker(true);
    if (mounted) _update(() => _playing = true);
  }

  void _syncPageForPosition(double pos, {bool animate = true}) {
    final activeSong = _resolveSong();
    if (activeSong == null || activeSong.bars.isEmpty) return;
    final idx = activeSong.barIndexAt(pos);
    if (idx < 0) return;
    final perPage = math.max(1, _barsPerPage);
    final target = idx ~/ perPage;
    if (target != _page) {
      _page = target;
      if (_pageCtrl.hasClients) {
        if (animate) {
          _pageCtrl.animateToPage(
            target,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        } else {
          _pageCtrl.jumpToPage(target);
        }
      }
    }
  }

  ({String shape, String sounding}) _chordAtPosition(
      SongAnalysis song, double pos) {
    if (song.bars.isEmpty) return (shape: 'C', sounding: 'C');
    final bar = song.barAt(pos) ?? song.bars.first;
    var sounding = bar.chord;
    for (final p in bar.parts) {
      if (pos >= p.start && pos < p.end) {
        sounding = p.chord;
        break;
      }
    }
    final spelledSounding = spellChordForKey(sounding, song.key);
    final shape = shapeFor(sounding, _capo, key: song.key);
    return (shape: shape, sounding: spelledSounding);
  }

  void _refreshClockSnapshot() {
    final song = _resolveSong();
    final pos = _clock.position;
    if (song != null) {
      final beatIdx = song.beatIndexAt(pos);
      if (song.beats.isNotEmpty) {
        final start = song.beats[beatIdx];
        final end = beatIdx + 1 < song.beats.length
            ? song.beats[beatIdx + 1]
            : start + 0.66;
        _clock.beatPhase =
            ((pos - start) / (end - start).clamp(0.05, 2.0)).clamp(0.0, 1.0);
        _clock.isDownbeat = beatIdx % _beatsPerBar == 0;
      }
      final nextChord = _chordAtPosition(song, pos);
      if (_clock.chordUnderCursor.value != nextChord) {
        _clock.chordUnderCursor.value = nextChord;
      }
      final barNum = song.barAt(pos)?.index ?? 0;
      final sec = pos.floor();
      final nextFooter =
          (seconds: sec, barNumber: barNum, fps: _clock.fps);
      if (_clock.footerClock.value != nextFooter) {
        _clock.footerClock.value = nextFooter;
      }
    }
    _clock.notify();
  }

  Future<void> _seek(double seconds) async {
    final song = _resolveSong() ?? _song;
    if (song == null) return;
    final target = seconds.clamp(0.0, song.duration);
    if (_started) {
      try {
        await _player
            .seek(Duration(milliseconds: (target * 1000).round()))
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    _position = target;
    _syncPageForPosition(target);
    _refreshClockSnapshot();
  }

  /// The loop as seconds, or null when the song has no bars or practice is off.
  (double, double)? get _loopSeconds {
    final song = _resolveSong() ?? _song;
    if (song == null || song.bars.isEmpty) return null;
    final from = _loopFrom.clamp(0, song.bars.length - 1);
    final to = _loopTo.clamp(from, song.bars.length - 1);
    return (song.bars[from].start, song.bars[to].end);
  }

  Future<void> _setSpeed(double speed) async {
    _update(() => _speed = speed);
    try {
      await _player.setPlaybackRate(speed);
    } catch (_) {}
  }

  Future<void> _setPractice(bool on) async {
    _update(() {
      _practice = on;
      if (on) {
        final song = _resolveSong() ?? _song;
        if (song != null && song.bars.isEmpty == false) {
          final bar = song.barAt(_position);
          _loopFrom = ((bar?.index ?? 1) - 1).clamp(0, song.bars.length - 1);
          _loopTo = (_loopFrom + 3).clamp(_loopFrom, song.bars.length - 1);
        }
      }
    });
    final loop = _loopSeconds;
    if (on && loop != null) await _seek(loop.$1);
  }

  Future<void> _playBar(int index) async {
    final song = _resolveSong();
    if (song == null || index < 0 || index >= song.bars.length) return;
    final bar = song.bars[index];
    _update(() {
      _tappedBar = index;
    });
    try {
      await _chordPlayer.stop();
      await _chordPlayer.play(BytesSource(ChordSynth.strum(bar.chord)),
          volume: 0.9);
    } catch (_) {}
    await _seek(bar.start);
    if (!_playing) await _toggle();
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _tappedBar == index) _update(() => _tappedBar = -1);
    });
  }

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1e6;
    final dt = _lastTick == 0 ? 0.016 : (now - _lastTick).clamp(0.001, 0.1);
    _lastTick = now;

    _framesThisSecond++;
    if (now - _fpsWindowStart >= 1.0) {
      _clock.fps = _framesThisSecond;
      _framesThisSecond = 0;
      _fpsWindowStart = now;
    }

    var pos = _clock.position;
    var finished = false;
    if (_playing) {
      pos += dt * _speed;
      final dur = _song?.duration ?? 0;
      if (dur > 0 && pos >= dur) {
        pos = dur;
        finished = true;
      }
    }
    _clock.position = pos;

    final env = _env;
    if (env != null) {
      final target = env.rmsAt(pos);
      _clock.rms += (target - _clock.rms) * math.min(1, dt * 18);
      _clock.centroid +=
          (env.centroidAt(pos) - _clock.centroid) * math.min(1, dt * 6);
      final attack = math.max(0.0, target - _clock.rms);
      _clock.kick = math.max(_clock.kick * (1 - dt * 6), attack * 3.2);
    }

    final activeSong = _resolveSong();
    final chordNow = activeSong?.barAt(pos)?.chord ?? '';
    if (chordNow.isNotEmpty && chordNow != _lastChord) {
      _lastChord = chordNow;
      _landing.forward(from: 0);
    }
    if (_playing && !finished) {
      _syncPageForPosition(pos);
      if (_metronome && activeSong != null && activeSong.beats.isNotEmpty) {
        final beatIdx = activeSong.beatIndexAt(pos);
        if (beatIdx != _lastClickBeat && pos >= activeSong.beats[beatIdx]) {
          _lastClickBeat = beatIdx;
          _playMetronomeClick(accent: beatIdx % _beatsPerBar == 0);
        }
      }
    }
    _refreshClockSnapshot();

    if (finished && mounted) {
      _syncTicker(false);
      _update(() => _playing = false);
    }
  }

  void _playMetronomeClick({required bool accent}) {
    final wav = accent
        ? _SongScreenState._clickAccentWav
        : _SongScreenState._clickBeatWav;
    unawaited(
      _clickPlayer.stop().then((_) => _clickPlayer.play(BytesSource(wav), volume: 0.75)).catchError((_) {}),
    );
  }

  SongAnalysis? _resolveSong() {
    final base = _display ?? _song;
    if (base == null) return null;
    if (_beatsPerBar == 4 && _firstDownbeat == 0) return base;
    if (identical(_regridSource, base) &&
        _regridBeats == _beatsPerBar &&
        _regridDownbeat == _firstDownbeat &&
        _regridCached != null) {
      return _regridCached;
    }
    final computed = regrid(
      base,
      beatsPerBar: _beatsPerBar,
      firstDownbeat: _firstDownbeat,
    );
    _regridSource = base;
    _regridBeats = _beatsPerBar;
    _regridDownbeat = _firstDownbeat;
    _regridCached = computed;
    return computed;
  }
}
