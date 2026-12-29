part of '../audio_tab_screen.dart';

extension _AudioTabPlayback on _AudioTabScreenState {
  Future<void> _togglePlayTab() async {
    if (_playing) {
      await _stopPlayback();
      return;
    }
    await _startTabPlayback(fromStart: _clock.position >= ((_tab?.duration ?? 0) - 0.1));
  }

  Future<void> _startTabPlayback({bool fromStart = false}) async {
    final tab = _tab;
    if (tab == null || tab.notes.isEmpty) return;
    final wav = TabSynth.renderTabWav(tab, speed: _speed);
    final startPos = fromStart ? 0.0 : _clock.position.clamp(0.0, tab.duration);
    try {
      final p = _ensurePlayer();
      await p.stop();
      await p.play(
        BytesSource(wav),
        position: Duration(milliseconds: ((startPos / _speed) * 1000).round()),
        volume: 0.92,
      );
    } catch (_) {}
    if (!mounted) return;
    _lastTickSec = 0.0;
    _clock.update(startPos, _activeNotesAt(tab, startPos));
    if (!_playTicker.isActive) _playTicker.start();
    _update(() => _playing = true);
  }

  Future<void> _stopPlayback() async {
    if (_playTicker.isActive) _playTicker.stop();
    _lastTickSec = 0.0;
    try {
      await _player?.stop();
    } catch (_) {}
    if (mounted && _playing) _update(() => _playing = false);
  }

  void _setSpeed(double spd) {
    final wasPlaying = _playing;
    _update(() => _speed = spd);
    if (wasPlaying) _startTabPlayback(fromStart: false);
  }

  void _onPlayTick(Duration elapsed) {
    final tab = _tab;
    if (tab == null || !_playing) return;
    final now = elapsed.inMicroseconds / 1e6;
    final dt = _lastTickSec == 0 ? 0.016 : (now - _lastTickSec).clamp(0.001, 0.1);
    _lastTickSec = now;
    final nextPos = _clock.position + dt * _speed;
    if (nextPos >= tab.duration + 0.15) {
      if (_loop) {
        _startTabPlayback(fromStart: true);
      } else {
        _stopPlayback();
      }
      return;
    }
    _clock.update(nextPos, _activeNotesAt(tab, nextPos));
    if (_tabScroll.hasClients && !_showAscii) {
      final targetX = (_AudioTabCanvasPainter.leftMargin + nextPos * _AudioTabScreenState._pxPerSec - 120)
          .clamp(0.0, _tabScroll.position.maxScrollExtent);
      _tabScroll.jumpTo(targetX);
    }
  }

  List<AudioTabNote> _activeNotesAt(AudioTabResult tab, double pos) => [
        for (final n in tab.notes)
          if (pos >= n.start - 0.02 && pos <= n.start + math.max(0.14, n.dur)) n,
      ];

  void _onTapTab(TapDownDetails d, AudioTabResult tab) {
    final hit = _AudioTabCanvasPainter.hitTestNote(
      tab,
      d.localPosition,
      _AudioTabScreenState._pxPerSec,
    );
    if (hit != null) {
      _update(() => _selectedNote = hit);
      final n = tab.notes[hit];
      _clock.update(n.start, _activeNotesAt(tab, n.start));
      _auditionNoteIndex(hit);
    } else {
      final seekSec = ((d.localPosition.dx - _AudioTabCanvasPainter.leftMargin) /
              _AudioTabScreenState._pxPerSec)
          .clamp(0.0, tab.duration);
      _update(() => _selectedNote = null);
      _clock.update(seekSec, _activeNotesAt(tab, seekSec));
      if (_playing) _startTabPlayback(fromStart: false);
    }
  }

  Future<void> _auditionNoteIndex(int index) async {
    final tab = _tab;
    if (tab == null || index < 0 || index >= tab.notes.length) return;
    final target = tab.notes[index];
    final slice = [
      for (final n in tab.notes)
        if ((n.start - target.start).abs() < 0.04) n,
    ];
    try {
      final ap = _ensureAuditionPlayer();
      await ap.stop();
      await ap.play(BytesSource(TabSynth.auditionSliceWav(slice)), volume: 0.9);
    } catch (_) {}
  }

  void _cycleSelectedNote(int index) {
    final tab = _tab;
    if (tab == null) return;
    final updated = tab.cycleNotePosition(index);
    _update(() => _tab = updated);
    if (index < updated.notes.length) {
      final n = updated.notes[index];
      _clock.update(n.start, [n]);
      _auditionNoteIndex(index);
    }
  }

  void _deleteSelectedNote(int index) {
    final tab = _tab;
    if (tab == null) return;
    _update(() {
      _tab = tab.removeNoteAt(index);
      _selectedNote = null;
    });
  }

  Future<void> _copyAsciiTab() async {
    final tab = _tab;
    if (tab == null) return;
    final s = L10n.of(context);
    await Clipboard.setData(ClipboardData(text: renderAudioTabAscii(tab)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.tabCopied)));
  }
}
