part of '../audio_tab_screen.dart';

extension _AudioTabControls on _AudioTabScreenState {
  Widget _buildCaptureStrip(Strings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              flex: 5,
              child: FilledButton.icon(
                onPressed: _transcribing ? null : (_recording ? _stopRecording : _startRecording),
                style: FilledButton.styleFrom(
                  backgroundColor: _recording ? kAccent : kInk,
                  foregroundColor: kPaper,
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                ),
                icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_none_rounded, size: 18),
                label: Text(
                  _recording ? s.audioTabStopRecord : s.audioTabRecord,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: OutlinedButton.icon(
                onPressed: (_recording || _transcribing) ? null : _pickAudioFile,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  side: BorderSide(color: kInk, width: 1.1),
                  padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                ),
                icon: const Icon(Icons.audio_file_outlined, size: 17),
                label: Text(
                  s.audioTabPickFile,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                _sourceLabel ?? s.audioTabSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11.5, color: kInkSoft),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: (_recording || _transcribing) ? null : _loadDemoRiff,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(Icons.auto_awesome_outlined, size: 15, color: kAccent),
              label: Text(
                s.audioTabDemo,
                style: TextStyle(
                  fontFamily: 'PlexArabic',
                  fontSize: 11.5,
                  color: kAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (_recording) _buildRecordingMeter(),
      ],
    );
  }

  Widget _buildRecordingMeter() {
    final secs = _recordSec.floor();
    final mins = secs ~/ 60;
    final rem = (secs % 60).toString().padLeft(2, '0');
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kAccent.withValues(alpha: 0.08),
        border: Border.all(color: kAccent.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: kAccent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            '$mins:$rem',
            style: TextStyle(
              fontFamily: 'TabMono',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: _liveLevel.clamp(0.03, 1.0),
                minHeight: 7,
                backgroundColor: kRule,
                valueColor: AlwaysStoppedAnimation<Color>(kAccent),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: kRule),
              color: kPaper,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              _liveNoteLabel ?? '—',
              style: TextStyle(
                fontFamily: 'TabMono',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _liveNoteLabel != null ? kAccent : kInkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsBar(Strings s, bool isAr) {
    Widget chip(String label, bool active, VoidCallback onTap) => GestureDetector(
          onTap: _transcribing ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: active ? kInk : Colors.transparent,
              border: Border.all(color: active ? kInk : kRule, width: active ? 1.3 : 1),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'PlexArabic',
                fontSize: 11,
                color: active ? kPaper : kInk,
              ),
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            chip(
              s.audioTabModeMelody,
              _options.mode == TabTranscriptionMode.melody,
              () => _updateOptions(_options.copyWith(mode: TabTranscriptionMode.melody)),
            ),
            chip(
              s.audioTabModePoly,
              _options.mode == TabTranscriptionMode.polyphonic,
              () => _updateOptions(_options.copyWith(mode: TabTranscriptionMode.polyphonic)),
            ),
            for (final t in tablib.tunings.values)
              chip(
                isAr ? t.nameAr : t.nameEn,
                _options.tuningId == t.id,
                () => _updateOptions(_options.copyWith(tuningId: t.id)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            chip(
              s.audioTabPosAuto,
              _options.position == TabPosition.auto,
              () => _updateOptions(_options.copyWith(position: TabPosition.auto)),
            ),
            chip(
              s.audioTabPosOpen,
              _options.position == TabPosition.open,
              () => _updateOptions(_options.copyWith(position: TabPosition.open)),
            ),
            chip(
              s.audioTabPosMid,
              _options.position == TabPosition.mid,
              () => _updateOptions(_options.copyWith(position: TabPosition.mid)),
            ),
            chip(
              s.audioTabPosHigh,
              _options.position == TabPosition.high,
              () => _updateOptions(_options.copyWith(position: TabPosition.high)),
            ),
            const SizedBox(width: 4),
            Text(
              '${s.audioTabOctave}:',
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
            ),
            for (final oct in const [-1, 0, 1])
              chip(
                oct > 0 ? '+1' : '$oct',
                _options.octaveShift == oct,
                () => _updateOptions(_options.copyWith(octaveShift: oct)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              s.audioTabSensitivity,
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  activeTrackColor: kAccent,
                  inactiveTrackColor: kRule,
                  thumbColor: kAccent,
                ),
                child: Slider(
                  value: _options.sensitivity,
                  min: 0.15,
                  max: 0.90,
                  divisions: 5,
                  onChanged: _transcribing
                      ? null
                      : (v) => _update(() => _options = _options.copyWith(sensitivity: v)),
                  onChangeEnd: _transcribing
                      ? null
                      : (v) => _updateOptions(_options.copyWith(sensitivity: v)),
                ),
              ),
            ),
            Text(
              '${s.sheetCapo}: ${_options.capo}',
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: _options.capo > 0
                  ? () => _updateOptions(_options.copyWith(capo: _options.capo - 1))
                  : null,
              icon: Icon(Icons.remove, size: 15, color: kInk),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: _options.capo < 7
                  ? () => _updateOptions(_options.copyWith(capo: _options.capo + 1))
                  : null,
              icon: Icon(Icons.add, size: 15, color: kInk),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSelectedNoteBar(Strings s, AudioTabResult tab) {
    final idx = _selectedNote;
    if (idx == null || idx < 0 || idx >= tab.notes.length) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          s.audioTabTapHint,
          style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
        ),
      );
    }
    final n = tab.notes[idx];
    const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    final noteName = '${names[n.midi % 12]}${n.midi ~/ 12 - 1}';
    final sLabel = tab.tuning.labels[n.stringIndex.clamp(0, tab.tuning.labels.length - 1)];
    final canMove = tab.alternatePositionsFor(n.midi).length > 1;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: kAccent.withValues(alpha: 0.45)),
        color: kAccent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            s.audioTabSelectedNote(noteName, sLabel, n.fret),
            style: TextStyle(
              fontFamily: 'PlexArabic',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _auditionNoteIndex(idx),
            icon: Icon(Icons.volume_up_outlined, size: 15, color: kInk),
            label: Text(
              s.audioTabAudition,
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11.5, color: kInk),
            ),
          ),
          if (canMove)
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _cycleSelectedNote(idx),
              icon: Icon(Icons.swap_vert_rounded, size: 15, color: kAccent),
              label: Text(
                s.audioTabMoveString,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11.5, color: kAccent),
              ),
            ),
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _deleteSelectedNote(idx),
            icon: Icon(Icons.delete_outline, size: 15, color: kInkSoft),
            label: Text(
              s.audioTabDeleteNote,
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11.5, color: kInkSoft),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaybackBar(Strings s, AudioTabResult tab) {
    Widget speedChip(double spd) {
      final active = (_speed - spd).abs() < 0.01;
      return GestureDetector(
        onTap: () => _setSpeed(spd),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: active ? kInk : Colors.transparent,
            border: Border.all(color: active ? kInk : kRule),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            '${spd}x',
            style: TextStyle(
              fontFamily: 'TabMono',
              fontSize: 11,
              color: active ? kPaper : kInk,
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: tab.notes.isEmpty ? null : _togglePlayTab,
          style: FilledButton.styleFrom(
            backgroundColor: _playing ? kAccent : kInk,
            foregroundColor: kPaper,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
          ),
          icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 18),
          label: Text(
            _playing ? s.audioTabStopTab : s.audioTabPlayTab,
            style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 12.5),
          ),
        ),
        speedChip(0.5),
        speedChip(0.75),
        speedChip(1.0),
        GestureDetector(
          onTap: () => _update(() => _loop = !_loop),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: _loop ? kAccent.withValues(alpha: 0.14) : Colors.transparent,
              border: Border.all(color: _loop ? kAccent : kRule),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.repeat_rounded, size: 14, color: _loop ? kAccent : kInkSoft),
                const SizedBox(width: 4),
                Text(
                  s.audioTabLoop,
                  style: TextStyle(
                    fontFamily: 'PlexArabic',
                    fontSize: 11,
                    color: _loop ? kAccent : kInk,
                  ),
                ),
              ],
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: tab.notes.isEmpty ? null : _copyAsciiTab,
          style: OutlinedButton.styleFrom(
            foregroundColor: kInk,
            side: BorderSide(color: kRule),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 32),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
          ),
          icon: const Icon(Icons.copy_outlined, size: 14),
          label: Text(
            s.tabCopy,
            style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11.5),
          ),
        ),
      ],
    );
  }
}
