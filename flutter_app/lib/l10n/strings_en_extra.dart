import 'strings.dart';

mixin StringsEnExtra on Strings {
  @override
  String get tabLegend =>
      'The tab is plain text in the band format: e B G D A E, numbers on the lines, ~ for a held note, | between bars.';
  @override
  String get tabError => 'Something went wrong while reading the file. Try another file.';
  @override
  String get tabBadXml => 'The file is not valid MusicXML. I cannot read it.';
  @override
  String tabWrongRoot(String root) => 'The file is $root; only score-partwise is supported.';
  @override
  String get tabNoNotes => 'The file has no notes in it at all.';
  @override
  String get tabBadMidi => 'The file is not valid MIDI.';
  @override
  String get tabSmpte => 'The file uses SMPTE timecode, which is not supported.';
  @override
  String get tabNoNotesMidi => 'The file has no notes.';
  @override
  String get tabNotAScore => 'This file is neither MusicXML nor MIDI. Pick a .musicxml, .xml or .mid file.';
  @override
  String get tabPictureFormat => 'a picture';
  @override
  String tabPictureHint(String format) =>
      'A $format file is a picture of a score, not the score: a tab needs the notes themselves, not their shape. Convert it to MusicXML first with a free tool called Audiveris (it reads PDFs and pictures and writes MusicXML), then pick the new file here.';
  @override
  String get tabZipEmpty => 'The zipped file has no score inside it.';
  @override
  String get tabAccepted =>
      'It takes MusicXML (.musicxml, .xml or a zipped .mxl) and MIDI (.mid or .midi). PDFs and pictures will not work directly, because they are a picture of the score, not the score.';
  @override
  String tabParseError(ParseErrorKindForUi kind, String value) {
    switch (kind) {
      case ParseErrorKindForUi.badXml:
        return tabBadXml;
      case ParseErrorKindForUi.wrongRoot:
        return tabWrongRoot(value);
      case ParseErrorKindForUi.noNotes:
        return tabNoNotes;
      case ParseErrorKindForUi.badMidi:
        return tabBadMidi;
      case ParseErrorKindForUi.smpte:
        return tabSmpte;
      case ParseErrorKindForUi.noNotesMidi:
        return tabNoNotesMidi;
      case ParseErrorKindForUi.notAScore:
        return tabNotAScore;
      case ParseErrorKindForUi.picture:
        return tabPictureHint(value);
      case ParseErrorKindForUi.zipEmpty:
        return tabZipEmpty;
      case ParseErrorKindForUi.failed:
        return tabError;
    }
  }
  // ---- the band
  // ---- the arrangement notes
  @override
  String get arrangeProposal => 'A suggested arrangement, not the original part.';
  @override
  String arrangeCapoOn(int capo) => 'Capo $capo keeps more of the shapes open.';
  @override
  String get arrangeCapoOff => 'No capo: the open shapes are available.';
  @override
  String get arrangeKeyboardRegister =>
      'Stays out of the keyboard register (the keyboard takes C4 and up).';
  @override
  String get arrangeMelodyFromTake =>
      'The melody comes from the recording itself, moved to a comfortable place on the neck.';
  @override
  String get arrangeLeadNoMelody =>
      'The melody is not known for this recording, so the lead guitar plays only chord and scale notes. No invented line.';
  @override
  String get arrangeBassPattern =>
      'Root on the first beat, the fifth on the third, and a half-step approach before the chord changes.';
  @override
  String get arrangeOudTuning => 'Oud tuning: C2 F2 A2 D3 G3 C4.';
  @override
  String get arrangeOudMelodyMoved => 'The melody is moved inside the oud range.';
  @override
  String get arrangeOudApprox =>
      'The melody is not known, so the oud plays chord notes inside the nearest maqam. Approximate, not a line.';
  @override
  String get arrangeOudChordOnly =>
      'The melody is not known, so the oud plays chord notes only, inside its range.';
  @override
  String get arrangePadRegister =>
      'A pad in C4–C5, above the guitar, so the two do not fight over the same register.';
  @override
  String get arrangeDrumPattern =>
      '4/4 pattern: kick on 1 and 3, snare on 2 and 4, hat on the eighths. Sections after the first add a snare at the end of the bar.';
  @override
  String get arrangeVoiceFits => 'The current range suits the voice (D3–A4). No transposition suggested.';
  @override
  String arrangeVoiceShift(int semis, bool up) =>
      'Suggest moving the song ${up ? 'up' : 'down'} $semis semitones so it sits comfortably for the voice.';
  @override
  String get arrangeVoiceNoMelody =>
      'The melody is not known, so there is no register suggestion. The melody comes first.';

  @override
  String get bandHeader => 'The band';
  @override
  String get bandTitle => 'Who takes what';
  @override
  String bandSubtitle(int from, int to, int total) =>
      'A suggested arrangement from the chart, not a final one. Bars $from–$to of $total.';
  @override
  String get bandLoading => 'Loading…';
  @override
  String get bandPrev => 'Back';
  @override
  String get bandNext => 'Next';
  @override
  String bandBeats(int bpm, String key) => '$bpm bpm · $key';
  @override
  String get bandFooter =>
      'These suggestions are built on the chords the analysis produced. If a chord is wrong, that whole part is wrong, so fixing it starts on the chart.';
  @override
  String get bandSave => 'Picture';
  @override
  String get bandSavedNoPath => 'The picture was made, but the phone would not save it';
  @override
  String get roleMelody => 'Melody';
  @override
  String get roleChordsBass => 'Chords and bass';
  @override
  String get roleRhythm => 'Rhythm';
  @override
  String get roleMelodyWords => 'Melody and words';
  @override
  String get bandFluteChartOnly =>
      'The analysis found no clear top line in these bars, so what is below is the chart itself, not a flute part.';
  @override
  String bandFluteFromTake(String range, String firstChord) =>
      'The top line of the same recording. $range First chord $firstChord.';
  @override
  String get bandPianoNote =>
      'Each chord with its notes written out: left hand at the root, right hand around C4. The inversion is written when the chart itself calls a different bass.';
  @override
  String get bandGuitarNote =>
      'The open shapes that get played: thickest string first, x means a string that is not struck. The arrows below are what the analysis heard in the recording.';
  @override
  String get bandVoiceLoading =>
      'Reading the melody line from the recording… until it lands, what is below is the chart itself.';
  @override
  String get bandVoiceChartOnly =>
      'It found no clear melody line in this recording, so what is below is the chart itself. The chord changes under the word, not above it.';
  @override
  String bandVoiceFromTake(String range) => '$range The chord changes under the word.';
  @override
  String bandRangeNote({
    required String instrument,
    required String low,
    required String high,
    required int span,
    required int outliers,
    required bool tooWide,
    required int shift,
    required int outside,
  }) {
    final head = '$instrument range $low–$high.';
    final spread = 'The line spans $span semitones${outliers > 0 ? ', with $outliers outlier notes outside it' : ''}.';
    if (tooWide) return '$head $spread That is wider than the range, so the key has to change.';
    if (shift == 0) {
      return outside == 0 ? '$head $spread The line sits inside it as it is.' : '$head $spread $outside notes fall outside it.';
    }
    final dir = shift > 0 ? 'up an octave' : 'down an octave';
    final times = shift.abs() > 1 ? ' ×${shift.abs()}' : '';
    final tail = outside == 0 ? '' : ' $outside notes still fall outside it.';
    return '$head $spread The line moved $dir$times.$tail';
  }

  @override
  String instrumentName(String id) => switch (id) {
        'flute' => 'Flute',
        'piano' => 'Piano',
        'guitar' => 'Guitar',
        'voice' => 'Voice',
        'bass' => 'Bass',
        'oud' => 'Oud',
        'keyboard' => 'Keyboard',
        'percussion' => 'Percussion',
        'leadGuitar' => 'Lead guitar',
        'rhythmGuitar' => 'Rhythm guitar',
        _ => id,
      };

  // ---- the tab's caveat line
  @override
  String tabCaveatLine(bool tempoUncertain, int uncertainCount) {
    final base = tempoUncertain
        ? 'Note by note from the recording, not a copy of the arrangement · tempo not certain'
        : 'Note by note from the recording, not a copy of the arrangement';
    if (uncertainCount == 0) return base;
    final word = uncertainCount == 1
        ? '1 note has no attack where it starts'
        : '$uncertainCount notes have no attack where they start';
    return '$base · $word';
  }

  // ---- note and mode names, which live in the theory tables in both scripts
  @override
  List<String> get noteNames => const ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  @override
  String modeName(String ar, String en) => en;
  @override
  String modeOnTonic(String modeAr, String modeEn, String tonic, bool isMaqam) =>
      isMaqam ? '$modeEn maqam on $tonic' : '$tonic $modeEn';

  // ---- the piano line's chord labels
  @override
  String get pianoRoot => 'root';
  @override
  String get pianoInv1 => '1st inversion';
  @override
  String get pianoInv2 => '2nd inversion';
  @override
  String get pianoInv3 => '3rd inversion';
  @override
  String pianoBass(String note) => 'bass $note';

  // ---- the printed part page
  @override
  String get printHeader => 'Awtar · The band';
  @override
  String get printChart => 'Chart';
  @override
  String get printNotAPart => 'Not a part';
  @override
  String get printFooter => 'A suggested arrangement from the chart, not a final one · Awtar';
  @override
  String get printNoName => 'Untitled';
  @override
  String printMeta(String key, int bpm, int from, int to, int total) =>
      '$key · $bpm bpm · bars $from–$to of $total';

  @override
  String get earAppName => 'Awtar';
  @override
  String get earTitle => 'Ear training';
  @override
  String earLevelTitle(int level) => const [
        'A note on the neck',
        'An interval between two notes',
        'The kind of chord',
        'A chord in a maqam',
        'The maqam'
      ][level - 1];
  @override
  String get earStreakNone => 'no streak yet';
  @override
  String earStreak(int streak) => '$streak in a row';
  @override
  String earScore(int right, int asked) => '$right of $asked at this level';
  @override
  String get earBack => 'Back';
  @override
  String earMisses(int count) => 'Misses ($count)';
  @override
  String get earNextQuestion => 'Next question';
  @override
  String get earPlayAgain => 'Hear it again';
  @override
  String get earListen => 'Listen';
  @override
  String earRight(int streak) => 'Right. The streak is $streak.';
  @override
  String get earWrong => 'Wrong. The right place is marked, and a miss resets the streak.';
  @override
  String get earTapInterval => 'Press the distance from the note you heard';
  @override
  String get earTapNote => 'Press where the note is on the neck';
  @override
  String get earListenLastMiss => 'Hear the last miss';
  @override
  String get earCorrect => 'Right';
  @override
  String earWasAnswer(String answer) => 'No, it was $answer';
  @override
  String get earNext => 'Next';
  @override
  String get earLevelLocked => 'The next level opens at 7 out of 10 here';
  @override
  String get earFooter =>
      'No timer. Take your time, and a miss resets the streak and is kept so you can come back to it.';
  @override
  String get earFirstNoteMarked => 'The first note is marked on the neck. Press the second one.';
  @override
  String earKeyMajor(String root) => 'Key of $root major — plays tonic (1) first, then the chord';
  @override
  String earKeyMinor(String root) => 'Key of $root minor (Nahawand) — plays tonic (1) first, then the chord';
  @override
  String get earOnce => 'once';
  @override
  String get earTwice => 'twice';
  @override
  String earTimes(int n) => '$n times';
  @override
  String earWeakest(String answer, String count) => 'What you miss most: $answer ($count)';
  @override
  String earAnswer(String key) {
    // the scoring keys stay as they are; only the label he reads is translated
    const map = {
      'ثانية': 'major 2nd',
      'ثالثة صغيرة': 'minor 3rd',
      'ثالثة كبيرة': 'major 3rd',
      'رابعة': 'perfect 4th',
      'خامسة': 'perfect 5th',
      'سادسة صغيرة': 'minor 6th',
      'سادسة كبيرة': 'major 6th',
      'أوكتاف': 'octave',
      'كبير': 'major',
      'صغير': 'minor',
      'ناقص': 'diminished',
      'زائد': 'augmented',
      'نهاوند': 'Nahawand',
      'حجاز': 'Hijaz',
      'صبا': 'Saba',
      'رست': 'Rast',
      'راست': 'Rast',
      'بياتي': 'Bayati',
      'مش مسافة من اللي فوق': 'not an interval from the note above',
    };
    return map[key] ?? key;
  }

  @override
  String earYourAnswer(String picked) => 'Your answer was $picked';

  @override
  String get homeRecentSongs => 'Recently analysed recordings';
  @override
  String get analyseOnDeviceNote => 'Analysis runs 100% on your phone without uploading any file.';
  @override
  String get sheetBand => 'Band parts';
  @override
  String sheetBestCapo(int capo) => 'Easiest capo: $capo';
  @override
  String get sheetCustomChord => 'Custom chord';
  @override
  String get sheetApplyChord => 'Apply';
  @override
  String get sheetMetronome => 'Click';
  @override
  String get tunerTuning => 'Tuning';
  @override
  String get tunerMicErrorGeneric => 'Could not read from the microphone';
  @override
  String get bandVoiceRange => 'Vocal range';
  @override
  String get bandVoiceBaritone => 'Baritone (mid)';
  @override
  String get bandVoiceTenor => 'Tenor / as written';
  @override
  String get bandVoiceLow => 'One octave down';
  @override
  String get tabCopy => 'Copy tab';
  @override
  String get tabCopied => 'Tab copied to clipboard';

  @override
  String get homeAudioTabTitle => 'Audio to Tab';
  @override
  String get homeAudioTabSubtitle => 'Record your guitar, hum a riff, or pick an audio file for an interactive tab';
  @override
  String get audioTabTitle => 'Audio to Tab';
  @override
  String get audioTabSubtitle => 'On-device tab extraction (Guitar · Oud · Bass) with live fretboard & playback';
  @override
  String get audioTabRecord => 'Record mic';
  @override
  String get audioTabStopRecord => 'Stop & transcribe';
  @override
  String get audioTabPickFile => 'Pick audio file';
  @override
  String get audioTabDemo => 'Try demo riff';
  @override
  String get audioTabModeMelody => 'Solo melody';
  @override
  String get audioTabModePoly => 'Guitar & chords';
  @override
  String get audioTabPosAuto => 'Auto';
  @override
  String get audioTabPosOpen => 'Open 0–4';
  @override
  String get audioTabPosMid => 'Mid 4–9';
  @override
  String get audioTabPosHigh => 'High 7–12';
  @override
  String get audioTabOctave => 'Octave';
  @override
  String get audioTabSensitivity => 'Sensitivity';
  @override
  String get audioTabTranscribing => 'Tracking pitches & building tab…';
  @override
  String get audioTabNoNotes => 'No clear notes detected — play closer to the mic or raise sensitivity.';
  @override
  String get audioTabPlayTab => 'Play tab';
  @override
  String get audioTabStopTab => 'Stop';
  @override
  String get audioTabLoop => 'Loop';
  @override
  String get audioTabViewVisual => 'Interactive';
  @override
  String get audioTabViewAscii => 'ASCII text';
  @override
  String get audioTabMoveString => 'Move string';
  @override
  String get audioTabDeleteNote => 'Delete';
  @override
  String get audioTabAudition => 'Hear';
  @override
  String get audioTabTapHint => 'Tap any fret number on the tab to hear it or move it to an easier string.';
  @override
  String get audioTabExtractFromSong => 'Audio tab';
  @override
  String audioTabStats(int notes, int bpm, int bars) => '$notes notes · $bpm BPM · $bars bars';
  @override
  String audioTabSelectedNote(String noteName, String stringLabel, int fret) =>
      '$noteName · string $stringLabel · fret $fret';
}
