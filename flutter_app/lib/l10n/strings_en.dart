import '../app_info.dart';
import 'strings.dart';
import 'strings_en_extra.dart';

class StringsEn extends Strings with StringsEnExtra {
  const StringsEn();
  @override
  String get languageName => 'English';
  @override
  String get appName => 'Awtar';
  @override
  String get appTagline => 'A practice notebook';
  @override
  String get homeQuestion => 'What are you working on tonight?';
  @override
  String get homeAnalyseTitle => 'Analyse a recording';
  @override
  String get homeAnalyseSubtitle => 'Pick a file and see its beat and its chords';
  @override
  String get homeTunerTitle => 'Tuner';
  @override
  String get homeTunerSubtitle => 'Tune by microphone';
  @override
  String get homeTabTitle => 'Tab from a score';
  @override
  String get homeTabSubtitle => 'MusicXML or MIDI, standard or drop D, bass or oud';
  @override
  String get homeEarTitle => 'Ear training';
  @override
  String get homeEarSubtitle => 'Five levels, from a note on the neck to a maqam';
  @override
  String get homeBandTitle => 'The band';
  @override
  String get homeBandSubtitle => 'Who plays what: a suggested part per player';
  @override
  String get homeReferenceTitle => 'Reference';
  @override
  String get homeReferenceSubtitle => 'Maqamat and scales, with the fretboard';
  @override
  String get homeOr => 'or';
  @override
  String get homeTryDemo => 'Try the example';
  @override
  String get homeTryDemoSubtitle => 'A short song already analysed, no file to pick';
  @override
  String get homeOffline => 'Everything is computed on the phone. No account, no internet.';
  @override
  String get aboutTitle => 'About';
  @override
  String get aboutBuiltBy => 'Built with Flutter, with no paid audio library';
  @override
  String get aboutVersion => 'Version';
  @override
  String get aboutLicence => 'Code and data are open';
  @override
  String referenceMaqamOf(String maqam, String tonic) => '$maqam on $tonic';
  @override
  String get referencePlayMaqam => 'Hear the maqam';
  @override
  String get referenceStop => 'Stop';
  @override
  String get referenceCentsLegend =>
      'The number beside a degree is cents: a half flat or a half sharp, not a Western note. The guitar plays the nearest fret, and that fret is not the note.';
  @override
  String get referenceRootNote => 'Root note';
  @override
  String get referenceScalesLegend =>
      'Each row: the notes of the scale, then its steps - ك whole, ن half, and a number for a step larger than a whole tone';
  @override
  String referenceScaleOf(String scale, String root) => '$scale on $root';
  @override
  String get referencePlayScale => 'Hear the scale';
  @override
  String get sheetAnalyseFile => 'Analyse a file';
  @override
  String sheetBpm(String bpm, String grid) => '$bpm bpm · $grid';
  @override
  String get sheetTempoSteady => 'steady tempo';
  @override
  String get sheetTempoUnsteady => 'unsteady tempo';
  @override
  String get sheetGridUnclear => 'The grid is not clear. Tap the beat and set it by ear.';
  @override
  String sheetKeyOverride(String detected) => 'The analysis said $detected. This key is your choice.';
  @override
  String get sheetChange => 'Change';
  @override
  String get sheetDegreeLegend => 'The number beside a chord is its degree in the maqam · ✳ a chord outside it';
  @override
  String get sheetNoTabLine =>
      'This recording has chords, not one line, and tab is read from a single line only. The chords and the beat are below as they are.';
  @override
  String get sheetSingleLineTab => 'Single-line tab';
  @override
  String get referenceTitle => 'Reference';
  @override
  String get referenceMaqamat => 'Maqamat';
  @override
  String get referenceScales => 'Scales';
  @override
  String get stepHalf => 'half';
  @override
  String get stepWhole => 'whole';
  @override
  String get stepWholeAndHalf => 'whole and a half';
  @override
  String referenceLoadFailed(String error) => 'Cannot read the maqam data: $error';
  @override
  String sheetBarChord(int bar) => 'Bar $bar chord';
  @override
  String sheetAnalysisSaid(String said) => 'The analysis said $said. Pick what is actually played.';
  @override
  String get sheetBackToAnalysis => 'Back to what the analysis said';
  @override
  String sheetLoadFailed(String error) => 'Cannot load the analysis: $error';
  @override
  String sheetBars(int beats) => '$beats beats';
  @override
  String get sheetCapo => 'Capo';
  @override
  String sheetCapoShape(String shape, String heard) => 'Shape $shape · sounds as $heard';
  @override
  String get sheetConfident => 'confident';
  @override
  String get sheetMedium => 'fairly sure';
  @override
  String get sheetUnsure => 'not sure';
  @override
  String get sheetPractice => 'Practice';
  @override
  String sheetLoop(int from, int to) => 'bars $from–$to';
  @override
  String get sheetFrom => 'from';
  @override
  String get sheetTo => 'to';
  @override
  String get sheetLoopHint =>
      'The loop returns to the first bar in the range. Long-press a chord to correct it.';
  @override
  String sheetBar(int bar) => 'Bar $bar';
  @override
  String sheetCapoShapeSounding(String sounding) => 'Capo shape · sounds as $sounding';
  @override
  String get sheetChordUnderCursor => 'The chord shape under the cursor';
  @override
  String get analyseTitle => 'Analyse a recording';
  @override
  String get analysePickPrompt => 'Pick an audio file from the phone';
  @override
  String get analyseWorkingBeat => 'Working out the beat and the chords…';
  @override
  String get analyseStopped => 'The analysis stopped';
  @override
  String get analyseCannotRead => 'Cannot read this file';
  @override
  String get analyseCorruptHint =>
      'The file is damaged or is not audio. Convert it to MP3 or WAV and try again.';
  @override
  String get analyseOpeningFiles => 'Opening the phone files…';
  @override
  String get analyseCannotOpenFiles => 'Cannot open the phone files';
  @override
  String get analysePickerHint =>
      'Close the app and open it again, or pick the file from the Files app.';
  @override
  String get analyseNoFile => 'No file chosen yet. Press "Pick an audio file" when you are ready.';
  @override
  String get analyseDecoding => 'Decoding the file…';
  @override
  String get analyseSilentTitle => 'This file has no sound';
  @override
  String get analyseSilentHint =>
      'The file you chose is not audio, or there is no sound inside it. Try another file.';
  @override
  String get analyseFormatTitle => 'Cannot open this format';
  @override
  String analyseFormatHint(String format) =>
      'The format ($format) is not supported on this phone, or the file is damaged. Convert it to MP3, M4A or WAV and try again.';
  @override
  String analyseLongFile(double minutes) =>
      'A long file (${minutes.toStringAsFixed(1)} minutes). The analysis is running, leave the app open';
  @override
  String get analyseFindingBeat => 'Finding the beat…';
  @override
  String get analyseCannotStart => 'Cannot start the analysis';
  @override
  String get analyseRestartHint => 'Close the app, open it again and try.';
  @override
  String get analyseChords => 'Working out the chords…';
  @override
  String get analyseKeySections => 'Finding the maqam and the sections…';
  @override
  String get analyseIncomplete => 'The analysis did not finish';
  @override
  String get analyseRetryHint => 'Try again, and if it keeps failing try a shorter file.';
  @override
  String analyseDone(double seconds) => 'Done in ${seconds.toStringAsFixed(1)} s';
  @override
  String get analyseSongDefault => 'Song';
  @override
  String get analyseCancelled => 'Cancelled. Nothing was saved.';
  @override
  String get analyseGenericError => 'Something went wrong';
  @override
  String analyseFileLabel(String file) => 'File: $file';
  @override
  String get analyseCancel => 'Cancel';
  @override
  String get analysePickButton => 'Pick an audio file';
  @override
  String get analyseRetry => 'Try again';
  @override
  String get analysePickAnother => 'Pick another file';
  @override
  String get analyseLeaveTitle => 'The analysis is still running';
  @override
  String get analyseLeaveBody => 'If you leave now the analysis is cancelled and nothing is saved.';
  @override
  String get analyseStay => 'Let me finish';
  @override
  String get analyseLeave => 'Leave';
  @override
  String get analyseSeconds => 's';
  @override
  String analyseElapsed(double seconds) => '${seconds.toStringAsFixed(1)} s';
  @override
  String get analyseTempo => 'Tempo';
  @override
  String analyseBpm(double bpm) => '${bpm.toStringAsFixed(1)} bpm';
  @override
  String get analyseKey => 'Key';
  @override
  String get analyseBarCount => 'Bars';
  @override
  String get analyseChordsReadNote =>
      'The chords are read from the recording: the confidence sits beside every bar, not hidden.';
  @override
  String get decodeEmptyTitle => 'The file is empty';
  @override
  String get decodeEmptyHint => 'The file you chose is empty, there is no sound in it. Try another file.';
  @override
  String get decodeSilentTitle => 'The file is silent';
  @override
  String get decodeSilentHint => 'The file came out silent, so it may be damaged or empty. Convert it to MP3 and try again.';
  @override
  String get decodeShortTitle => 'The file is too short';
  @override
  String decodeShortHint(double seconds) =>
      'The file is under a second (${seconds.toStringAsFixed(2)} s). Pick a passage of at least a few seconds.';
  @override
  String get keySheetTitle => 'Key and maqam';
  @override
  String get keyMinor => 'minor';
  @override
  String get keyMajor => 'major';
  @override
  String keyDetectedSaid(String root, String mode) => 'The analysis said $root $mode · ';
  @override
  String keyBarCount(int bars) => bars == 1 ? '1 bar' : '$bars bars';
  @override
  String keyInMode(int inMode, int bars) => '$inMode of $bars bars are inside the maqam';
  @override
  String get keyChordsOfKey => 'The chords of this key';
  @override
  String keyChordsChanged(int count) => count == 1 ? ' · 1 chord will change' : ' · $count chords will change';
  @override
  String get keyChordsUnchanged => ' · the chords stay as they are';
  @override
  String get keyMaqamExplains =>
      'The maqam changes the scale and the degree each bar rests on. Quarter tones have no equal-tempered chords, so the names stay as the analysis heard them.';
  @override
  String get keyFixChordsOutside => 'Fix chords outside the scale';
  @override
  String get keyTonic => 'Tonic';
  @override
  String get keyScale => 'Scale';
  @override
  String get keyMaqamat => 'Maqamat';
  @override
  String get keyTransposeNote =>
      'The key explains what was heard: the same chords, with a different scale and different degrees. Transposing is the capo, below.';
  @override
  String get keyBackToAnalysis => 'Back to the analysis';
  @override
  String get keyAsAnalysed => 'As analysed';
  @override
  String get keyApply => 'Apply';
  @override
  String get pdfBack => 'Back';
  @override
  String pdfPages(int count) => count == 1 ? '1 page · A4' : '$count pages · A4';
  @override
  String get pdfSaving => 'Saving…';
  @override
  String get pdfSave => 'Save PDF';
  @override
  String get pdfSavedOnPhone => 'The PDF was made, but the file was saved on the phone';
  @override
  String get tunerTitle => 'Tuner';
  @override
  String get tunerPressToStart => 'Press to start';
  @override
  String get tunerListening => 'Listening…';
  @override
  String get tunerMicNeeded =>
      'The tuner needs the microphone to hear the string. Turn the microphone on in the app settings and try again.';
  @override
  String get tunerStopped => 'Stopped';
  @override
  String tunerFilling(int have, int of) => 'Listening… ($have of $of)';
  @override
  String get tunerNoSound => 'No sound. Bring the phone closer to the string.';
  @override
  String get tunerNoPitch => 'Something is there but not a clear note. Play one string and let it ring.';
  @override
  String get tunerStop => 'Stop';
  @override
  String get tunerStart => 'Start listening';
  @override
  String get tunerOpenSettings => 'Open app settings';
  @override
  String tunerMicError(String error) => 'Microphone error: $error';
  @override
  String tunerMicCannotOpen(String error) => 'Cannot open the microphone: $error';
  @override
  String tunerCents(double hz, int cents) => '$cents cents · ${hz.toStringAsFixed(1)} Hz';
  @override
  String get aboutCommit => 'Commit';
  @override
  String get aboutBuiltAt => 'Built at';
  @override
  String get aboutLocalBuild => 'local build, not from CI';
  @override
  String aboutBugLine(String buildLine) =>
      'If something goes wrong, send this line exactly as it is:\nAwtar ${AppInfo.line} · $buildLine';
  @override
  String get settingsLanguage => 'Language';
  @override
  String get settingsArabic => 'عربي';
  @override
  String get settingsEnglish => 'English';
  @override
  String get settingsDark => 'Dark mode';
  @override
  String get settingsLight => 'Light mode';
  @override
  String get tabTitle => 'Tab from a score';
  @override
  String get tabReading => 'Reading…';
  @override
  String get tabPickFile => 'Pick the score file';
  @override
  String tabScoreLine(String part, int notes) => '$part · $notes notes';
  @override
  String tabSummary(int bars, int notes, int outside) =>
      '$bars bars · $notes notes${outside == 0 ? '' : ' · $outside notes outside the range'}';
}
