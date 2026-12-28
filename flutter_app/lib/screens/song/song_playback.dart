part of '../song_screen.dart';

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
    final idx = activeSong.bars.indexWhere((b) => pos >= b.start && pos < b.end);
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
    _syncPageForPosition(target);
    if (mounted) _update(() => _position = target);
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
      _fps = _framesThisSecond;
      _framesThisSecond = 0;
      _fpsWindowStart = now;
    }

    var pos = _position;
    if (_playing) {
      pos += dt * _speed;
      final dur = _song?.duration ?? 0;
      if (dur > 0 && pos >= dur) {
        pos = dur;
        _playing = false;
        _syncTicker(false);
      }
    }
    final env = _env;
    if (env != null) {
      final target = env.rmsAt(pos);
      _smoothRms += (target - _smoothRms) * math.min(1, dt * 18);
      _smoothCentroid +=
          (env.centroidAt(pos) - _smoothCentroid) * math.min(1, dt * 6);
      final attack = math.max(0.0, target - _smoothRms);
      _kick = math.max(_kick * (1 - dt * 6), attack * 3.2);
    }
    final activeSong = _resolveSong();
    final chordNow = activeSong?.barAt(pos)?.chord ?? '';
    if (chordNow.isNotEmpty && chordNow != _lastChord) {
      _lastChord = chordNow;
      _landing.forward(from: 0);
    }
    if (_playing) {
      _syncPageForPosition(pos);
    }
    if (mounted) _update(() => _position = pos);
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
