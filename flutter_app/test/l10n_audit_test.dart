import 'dart:io';

import 'package:awtar/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

/// Screens that have been moved to the strings file. A file on this list must not hold an Arabic
/// literal any more: that is what "no half-translated screens" means as a check rather than a
/// promise. When a screen is migrated, add it here and the test keeps it honest.
const _migrated = <String>[
  'lib/screens/home_screen.dart',
  'lib/screens/about_screen.dart',
  'lib/screens/tuner_screen.dart',
  'lib/screens/pdf_preview_screen.dart',
  'lib/screens/key_sheet.dart',
  'lib/screens/analyse_screen.dart',
  'lib/screens/song_screen.dart',
  'lib/screens/reference_screen.dart',
  'lib/screens/ear_screen.dart',
  'lib/screens/audio_tab_screen.dart',
  'lib/screens/audio_tab/audio_tab_painter.dart',
  'lib/screens/audio_tab/audio_tab_controls.dart',
  'lib/screens/audio_tab/audio_tab_playback.dart',
];

final _arabic = RegExp(r'[\u0600-\u06FF]');
// a literal that does not cross a line: the looser pattern ran from one quote to the next one two
// statements later and reported the code between them as a string
final _literal = RegExp(r"'([^'\\\n]*(?:\\.[^'\\\n]*)*)'");

/// Every getter, read out of both implementations, so a new string cannot ship empty in one
/// language: an empty label is the half-translated screen in its most common form.
List<String> _all(Strings s) => [
      s.languageName,
      s.appName,
      s.appTagline,
      s.homeQuestion,
      s.homeAnalyseTitle,
      s.homeAnalyseSubtitle,
      s.homeTunerTitle,
      s.homeTunerSubtitle,
      s.homeTabTitle,
      s.homeTabSubtitle,
      s.homeEarTitle,
      s.homeEarSubtitle,
      s.homeBandTitle,
      s.homeBandSubtitle,
      s.homeReferenceTitle,
      s.homeReferenceSubtitle,
      s.homeOr,
      s.homeTryDemo,
      s.homeTryDemoSubtitle,
      s.homeOffline,
      s.aboutTitle,
      s.aboutBuiltBy,
      s.aboutVersion,
      s.aboutLicence,
      s.aboutCommit,
      s.aboutBuiltAt,
      s.aboutLocalBuild,
      s.aboutBugLine('build'),
      s.tunerTitle,
      s.tunerPressToStart,
      s.tunerListening,
      s.tunerMicNeeded,
      s.tunerStopped,
      s.tunerFilling(1, 2),
      s.tunerNoSound,
      s.tunerNoPitch,
      s.tunerStop,
      s.tunerStart,
      s.tunerOpenSettings,
      s.tunerMicError('e'),
      s.tunerMicCannotOpen('e'),
      s.tunerCents(110, -12),
      s.pdfBack,
      s.pdfPages(2),
      s.pdfSaving,
      s.pdfSave,
      s.pdfSavedOnPhone,
      s.keySheetTitle,
      s.keyMinor,
      s.keyMajor,
      s.keyDetectedSaid('C', 'major'),
      s.keyBarCount(4),
      s.keyInMode(2, 4),
      s.keyChordsOfKey,
      s.keyChordsChanged(2),
      s.keyChordsUnchanged,
      s.keyMaqamExplains,
      s.keyFixChordsOutside,
      s.keyTonic,
      s.keyScale,
      s.keyMaqamat,
      s.keyTransposeNote,
      s.keyBackToAnalysis,
      s.keyAsAnalysed,
      s.keyApply,
      s.analyseTitle,
      s.analysePickPrompt,
      s.analyseWorkingBeat,
      s.analyseStopped,
      s.analyseCannotRead,
      s.analyseCorruptHint,
      s.analyseOpeningFiles,
      s.analyseCannotOpenFiles,
      s.analysePickerHint,
      s.analyseNoFile,
      s.analyseDecoding,
      s.analyseSilentTitle,
      s.analyseSilentHint,
      s.analyseFormatTitle,
      s.analyseFormatHint('WMA'),
      s.analyseLongFile(6.5),
      s.analyseFindingBeat,
      s.analyseCannotStart,
      s.analyseRestartHint,
      s.analyseChords,
      s.analyseKeySections,
      s.analyseIncomplete,
      s.analyseRetryHint,
      s.analyseDone(4.2),
      s.analyseSongDefault,
      s.analyseCancelled,
      s.analyseGenericError,
      s.analyseFileLabel('a.mp3'),
      s.analyseCancel,
      s.analysePickButton,
      s.analyseRetry,
      s.analysePickAnother,
      s.analyseLeaveTitle,
      s.analyseLeaveBody,
      s.analyseStay,
      s.analyseLeave,
      s.analyseSeconds,
      s.decodeEmptyTitle,
      s.decodeEmptyHint,
      s.decodeSilentTitle,
      s.decodeSilentHint,
      s.decodeShortTitle,
      s.decodeShortHint(0.4),
      s.sheetBarChord(3),
      s.sheetAnalysisSaid('C major'),
      s.sheetBackToAnalysis,
      s.sheetLoadFailed('e'),
      s.sheetBars(4),
      s.sheetCapo,
      s.sheetCapoShape('C', 'D'),
      s.sheetConfident,
      s.sheetMedium,
      s.sheetUnsure,
      s.sheetPractice,
      s.sheetLoop(1, 2),
      s.sheetFrom,
      s.sheetTo,
      s.sheetLoopHint,
      s.sheetBar(2),
      s.sheetCapoShapeSounding('D'),
      s.sheetChordUnderCursor,
      s.referenceTitle,
      s.referenceMaqamat,
      s.referenceScales,
      s.stepHalf,
      s.stepWhole,
      s.stepWholeAndHalf,
      s.referenceLoadFailed('e'),
      s.sheetAnalyseFile,
      s.sheetBpm('120', '4/4'),
      s.sheetTempoSteady,
      s.sheetTempoUnsteady,
      s.sheetGridUnclear,
      s.sheetKeyOverride('C major'),
      s.sheetChange,
      s.sheetDegreeLegend,
      s.sheetNoTabLine,
      s.sheetSingleLineTab,
      s.referenceMaqamOf('M', 'R'),
      s.referencePlayMaqam,
      s.referenceStop,
      s.referenceCentsLegend,
      s.referenceRootNote,
      s.referenceScalesLegend,
      s.referenceScaleOf('S', 'R'),
      s.referencePlayScale,
      s.earAppName,
      s.earTitle,
      s.earLevelTitle(1),
      s.earStreakNone,
      s.earStreak(3),
      s.earScore(4, 10),
      s.earBack,
      s.earMisses(2),
      s.earNextQuestion,
      s.earPlayAgain,
      s.earListen,
      s.earRight(3),
      s.earWrong,
      s.earTapInterval,
      s.earTapNote,
      s.earListenLastMiss,
      s.earCorrect,
      s.earWasAnswer('X'),
      s.earNext,
      s.earLevelLocked,
      s.earFooter,
      s.earFirstNoteMarked,
      s.earKeyMajor('C'),
      s.earOnce,
      s.earTwice,
      s.earTimes(4),
      s.earWeakest('X', 'twice'),
      s.earAnswer('ثانية'),
      s.earYourAnswer('X'),
      s.settingsLanguage,
      s.settingsArabic,
      s.settingsEnglish,
      s.homeRecentSongs,
      s.analyseOnDeviceNote,
      s.sheetBand,
      s.sheetBestCapo(2),
      s.sheetCustomChord,
      s.sheetApplyChord,
      s.tunerTuning,
      s.tunerMicErrorGeneric,
      s.bandVoiceRange,
      s.bandVoiceBaritone,
      s.bandVoiceTenor,
      s.bandVoiceLow,
      s.tabCopy,
      s.tabCopied,
    ];

void main() {
  test('migrated screens hold no Arabic text', () {
    for (final path in _migrated) {
      final src = File(path).readAsStringSync();
      final offenders = _literal
          .allMatches(src)
          .map((m) => m.group(1)!)
          .where(_arabic.hasMatch)
          .toList();
      expect(offenders, isEmpty, reason: '$path still holds: $offenders');
    }
  });

  test('both languages answer every string', () {
    for (final s in <Strings>[const StringsAr(), const StringsEn()]) {
      final all = _all(s);
      expect(all.length, 197);
      for (final value in all) {
        expect(value.trim(), isNotEmpty, reason: s.runtimeType.toString());
      }
    }
  });

  test('English is actually English and Arabic is actually Arabic', () {
    final ar = _all(const StringsAr()).join(' ');
    final en = _all(const StringsEn()).join(' ');
    expect(_arabic.hasMatch(ar), isTrue);
    // the two labels that must stay in their own script are the language names themselves
    expect(_arabic.hasMatch(en), isTrue); // only "عربي" in the language switch
    final enWithoutSwitch = _all(const StringsEn())
        .where((v) =>
            v != const StringsEn().settingsArabic &&
            v != const StringsEn().referenceScalesLegend)
        .join(' ');
    expect(_arabic.hasMatch(enWithoutSwitch), isFalse);
  });
}
