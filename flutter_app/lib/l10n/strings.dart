import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;
import 'strings_ar.dart';
import 'strings_en.dart';
export 'strings_ar.dart';
export 'strings_en.dart';

/// Every word the app says, in one place, in both languages.
///
/// One interface, two implementations, and no string in a screen: a screen asks for `L10n.of(context)`
/// and reads a getter. A half-translated screen is impossible to ship by accident because a screen
/// that has not been migrated still holds Arabic literals, and the audit test in
/// test/l10n_audit_test.dart lists the migrated files and fails if one of them grows a literal back.

/// The parse failures the strings can word, mirroring ParseErrorKind without importing it.
enum ParseErrorKindForUi { badXml, wrongRoot, noNotes, badMidi, smpte, noNotesMidi, notAScore, picture, zipEmpty, failed }

enum AppLang { ar, en }


abstract class Strings {
  const Strings();

  /// The name of the language, in that language, for the switch.
  String get languageName;
  String get appName;
  String get appTagline;

  // ---- home
  String get homeQuestion;
  String get homeAnalyseTitle;
  String get homeAnalyseSubtitle;
  String get homeTunerTitle;
  String get homeTunerSubtitle;
  String get homeTabTitle;
  String get homeTabSubtitle;
  String get homeEarTitle;
  String get homeEarSubtitle;
  String get homeBandTitle;
  String get homeBandSubtitle;
  String get homeReferenceTitle;
  String get homeReferenceSubtitle;
  String get homeOr;
  String get homeTryDemo;
  String get homeTryDemoSubtitle;
  String get homeOffline;

  // ---- about
  String get aboutTitle;
  String get aboutBuiltBy;
  String get aboutVersion;
  String get aboutLicence;

  // ---- about screen
  String get aboutCommit;
  String get aboutBuiltAt;
  String get aboutLocalBuild;
  String aboutBugLine(String buildLine);

  // ---- tuner
  String get tunerTitle;
  String get tunerPressToStart;
  String get tunerListening;
  String get tunerMicNeeded;
  String get tunerStopped;
  String tunerFilling(int have, int of);
  String get tunerNoSound;
  String get tunerNoPitch;
  String get tunerStop;
  String get tunerStart;
  String get tunerOpenSettings;
  String tunerMicError(String error);
  String tunerMicCannotOpen(String error);
  String tunerCents(double hz, int cents);

  // ---- pdf preview
  String get pdfBack;
  String pdfPages(int count);
  String get pdfSaving;
  String get pdfSave;
  String get pdfSavedOnPhone;

  // ---- key sheet
  String get keySheetTitle;
  String get keyMinor;
  String get keyMajor;
  String keyDetectedSaid(String root, String mode);
  String keyBarCount(int bars);
  String keyInMode(int inMode, int bars);
  String get keyChordsOfKey;
  String keyChordsChanged(int count);
  String get keyChordsUnchanged;
  String get keyMaqamExplains;
  String get keyFixChordsOutside;
  String get keyTonic;
  String get keyScale;
  String get keyMaqamat;
  String get keyTransposeNote;
  String get keyBackToAnalysis;
  String get keyAsAnalysed;
  String get keyApply;

  // ---- analyse screen
  String get analyseTitle;
  String get analysePickPrompt;
  String get analyseWorkingBeat;
  String get analyseStopped;
  String get analyseCannotRead;
  String get analyseCorruptHint;
  String get analyseOpeningFiles;
  String get analyseCannotOpenFiles;
  String get analysePickerHint;
  String get analyseNoFile;
  String get analyseDecoding;
  String get analyseSilentTitle;
  String get analyseSilentHint;
  String get analyseFormatTitle;
  String analyseFormatHint(String format);
  String analyseLongFile(double minutes);
  String get analyseFindingBeat;
  String get analyseCannotStart;
  String get analyseRestartHint;
  String get analyseChords;
  String get analyseKeySections;
  String get analyseIncomplete;
  String get analyseRetryHint;
  String analyseDone(double seconds);
  String get analyseSongDefault;
  String get analyseCancelled;
  String get analyseGenericError;
  String analyseFileLabel(String file);
  String get analyseCancel;
  String get analysePickButton;
  String get analyseRetry;
  String get analysePickAnother;
  String get analyseLeaveTitle;
  String get analyseLeaveBody;
  String get analyseStay;
  String get analyseLeave;
  String get analyseSeconds;
  String analyseElapsed(double seconds);
  String get analyseTempo;
  String analyseBpm(double bpm);
  String get analyseKey;
  String get analyseBarCount;
  String get analyseChordsReadNote;
  String get decodeEmptyTitle;
  String get decodeEmptyHint;
  String get decodeSilentTitle;
  String get decodeSilentHint;
  String get decodeShortTitle;
  String decodeShortHint(double seconds);

  // ---- the sheet
  String sheetBarChord(int bar);
  String sheetAnalysisSaid(String said);
  String get sheetBackToAnalysis;
  String sheetLoadFailed(String error);
  String sheetBars(int beats);
  String get sheetCapo;
  String sheetCapoShape(String shape, String heard);
  String get sheetConfident;
  String get sheetMedium;
  String get sheetUnsure;
  String get sheetPractice;
  String sheetLoop(int from, int to);
  String get sheetFrom;
  String get sheetTo;
  String get sheetLoopHint;
  String sheetBar(int bar);
  String sheetCapoShapeSounding(String sounding);
  String get sheetChordUnderCursor;

  // ---- reference
  String get referenceTitle;
  String get referenceMaqamat;
  String get referenceScales;
  String get stepHalf;
  String get stepWhole;
  String get stepWholeAndHalf;
  String referenceLoadFailed(String error);

  // ---- the sheet masthead
  String get sheetAnalyseFile;
  String sheetBpm(String bpm, String grid);
  String get sheetTempoSteady;
  String get sheetTempoUnsteady;
  String get sheetGridUnclear;
  String sheetKeyOverride(String detected);
  String get sheetChange;
  String get sheetDegreeLegend;
  String get sheetNoTabLine;
  String get sheetSingleLineTab;

  // ---- reference panels
  String referenceMaqamOf(String maqam, String tonic);
  String get referencePlayMaqam;
  String get referenceStop;
  String get referenceCentsLegend;
  String get referenceRootNote;
  String get referenceScalesLegend;
  String referenceScaleOf(String scale, String root);
  String get referencePlayScale;

  // ---- ear training
  String get earAppName;
  String get earTitle;
  String earLevelTitle(int level);
  String get earStreakNone;
  String earStreak(int streak);
  String earScore(int right, int asked);
  String get earBack;
  String earMisses(int count);
  String get earNextQuestion;
  String get earPlayAgain;
  String get earListen;
  String earRight(int streak);
  String get earWrong;
  String get earTapInterval;
  String get earTapNote;
  String get earListenLastMiss;
  String get earCorrect;
  String earWasAnswer(String answer);
  String get earNext;
  String get earLevelLocked;
  String get earFooter;
  String get earFirstNoteMarked;
  String earKeyMajor(String root);
  String earKeyMinor(String root);
  String get earOnce;
  String get earTwice;
  String earTimes(int n);
  String earWeakest(String answer, String count);
  /// The answer labels the questions are scored by, in the language on screen.
  String earAnswer(String key);
  String earYourAnswer(String picked);

  // ---- home recent songs
  String get homeRecentSongs;

  // ---- analyse on-device note
  String get analyseOnDeviceNote;

  // ---- sheet extras
  String get sheetBand;
  String sheetBestCapo(int capo);
  String get sheetCustomChord;
  String get sheetApplyChord;
  String get sheetMetronome;

  // ---- tuner extras
  String get tunerTuning;
  String get tunerMicErrorGeneric;

  // ---- band vocal range
  String get bandVoiceRange;
  String get bandVoiceBaritone;
  String get bandVoiceTenor;
  String get bandVoiceLow;

  // ---- tab from a score
  String get tabTitle;
  String get tabReading;
  String get tabPickFile;
  String get tabCopy;
  String get tabCopied;
  String tabScoreLine(String part, int notes);
  String tabSummary(int bars, int notes, int outside);
  String get tabLegend;
  String get tabError;
  String get tabBadXml;
  String tabWrongRoot(String root);
  String get tabNoNotes;
  String get tabBadMidi;
  String get tabSmpte;
  String get tabNoNotesMidi;
  String get tabNotAScore;
  String get tabPictureFormat;
  String tabPictureHint(String format);
  String get tabZipEmpty;
  String get tabAccepted;
  /// The sentence for a score that could not be read.
  String tabParseError(ParseErrorKindForUi kind, String value);

  // ---- the arrangement notes
  String get arrangeProposal;
  String arrangeCapoOn(int capo);
  String get arrangeCapoOff;
  String get arrangeKeyboardRegister;
  String get arrangeMelodyFromTake;
  String get arrangeLeadNoMelody;
  String get arrangeBassPattern;
  String get arrangeOudTuning;
  String get arrangeOudMelodyMoved;
  String get arrangeOudApprox;
  String get arrangeOudChordOnly;
  String get arrangePadRegister;
  String get arrangeDrumPattern;
  String get arrangeVoiceFits;
  String arrangeVoiceShift(int semis, bool up);
  String get arrangeVoiceNoMelody;

  // ---- the band
  String get bandHeader;
  String get bandTitle;
  String bandSubtitle(int from, int to, int total);
  String get bandLoading;
  String get bandPrev;
  String get bandNext;
  String bandBeats(int bpm, String key);
  String get bandFooter;
  String get bandSave;
  String get bandSavedNoPath;
  String get roleMelody;
  String get roleChordsBass;
  String get roleRhythm;
  String get roleMelodyWords;
  String get bandFluteChartOnly;
  String bandFluteFromTake(String range, String firstChord);
  String get bandPianoNote;
  String get bandGuitarNote;
  String get bandVoiceLoading;
  String get bandVoiceChartOnly;
  String bandVoiceFromTake(String range);
  /// The one sentence under a card about the line's range: built here because the two languages
  /// order its parts differently.
  String bandRangeNote({
    required String instrument,
    required String low,
    required String high,
    required int span,
    required int outliers,
    required bool tooWide,
    required int shift,
    required int outside,
  });
  /// What each part is called on its card and on its printed page.
  String instrumentName(String id);

  // ---- the tab's caveat line
  String tabCaveatLine(bool tempoUncertain, int uncertainCount);

  // ---- note and mode names, which live in the theory tables in both scripts
  List<String> get noteNames;
  String modeName(String ar, String en);
  String modeOnTonic(String modeAr, String modeEn, String tonic, bool isMaqam);

  // ---- the piano line's chord labels
  String get pianoRoot;
  String get pianoInv1;
  String get pianoInv2;
  String get pianoInv3;
  String pianoBass(String note);

  // ---- the printed part page
  String get printHeader;
  String get printChart;
  String get printNotAPart;
  String get printFooter;
  String get printNoName;
  String printMeta(String key, int bpm, int from, int to, int total);

  // ---- settings
  String get settingsLanguage;
  String get settingsArabic;
  String get settingsEnglish;
  /// The theme switch: what the button will do, read out for anyone who needs it named.
  String get settingsDark;
  String get settingsLight;

  // ---- audio-to-tab studio
  String get homeAudioTabTitle;
  String get homeAudioTabSubtitle;
  String get audioTabTitle;
  String get audioTabSubtitle;
  String get audioTabRecord;
  String get audioTabStopRecord;
  String get audioTabPickFile;
  String get audioTabDemo;
  String get audioTabModeMelody;
  String get audioTabModePoly;
  String get audioTabPosAuto;
  String get audioTabPosOpen;
  String get audioTabPosMid;
  String get audioTabPosHigh;
  String get audioTabOctave;
  String get audioTabSensitivity;
  String get audioTabTranscribing;
  String get audioTabNoNotes;
  String get audioTabPlayTab;
  String get audioTabStopTab;
  String get audioTabLoop;
  String get audioTabViewVisual;
  String get audioTabViewAscii;
  String get audioTabMoveString;
  String get audioTabDeleteNote;
  String get audioTabAudition;
  String get audioTabTapHint;
  String get audioTabExtractFromSong;
  String audioTabStats(int notes, int bpm, int bars);
  String audioTabSelectedNote(String noteName, String stringLabel, int fret);
}


/// The chosen language, held for the whole app and written to the same small JSON file the key
/// override and the chord corrections use.
class LanguageController extends ChangeNotifier {
  LanguageController(this._lang);

  AppLang _lang;
  AppLang get lang => _lang;
  Strings get strings => _lang == AppLang.ar ? const StringsAr() : const StringsEn();
  TextDirection get direction =>
      _lang == AppLang.ar ? TextDirection.rtl : TextDirection.ltr;

  static const _channel = MethodChannel('awtar/state');
  static const _key = 'language';

  static Future<LanguageController> load() async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': _key});
    } catch (_) {
      raw = null;
    }
    // English is the app's default. A phone that has never chosen a language gets English; the
    // switch is on the first screen for anyone who wants Arabic.
    return LanguageController(raw == 'ar' ? AppLang.ar : AppLang.en);
  }

  Future<void> set(AppLang lang) async {
    if (lang == _lang) return;
    _lang = lang;
    notifyListeners();
    try {
      await _channel.invokeMethod<dynamic>(
          'save', {'key': _key, 'value': lang == AppLang.en ? 'en' : 'ar'});
    } on MissingPluginException {
      // no platform side (web, tests): the choice lasts for the session
    } on PlatformException {
      // a read-only store must not take the screen down
    }
  }
}

/// Reads the strings and the direction for the current language.
class L10n extends InheritedNotifier<LanguageController> {
  const L10n({super.key, required LanguageController controller, required super.child})
      : super(notifier: controller);

  static LanguageController? maybeControllerOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<L10n>()?.notifier;

  /// Falls back to Arabic when a widget is built outside the app tree, which is what a widget test
  /// does: the primary language is the honest default rather than an assert in a test run.
  static Strings of(BuildContext context) =>
      maybeControllerOf(context)?.strings ?? const StringsAr();

  static AppLang langOf(BuildContext context) =>
      maybeControllerOf(context)?.lang ?? AppLang.ar;

  static TextDirection directionOf(BuildContext context) =>
      maybeControllerOf(context)?.direction ?? TextDirection.rtl;
}
