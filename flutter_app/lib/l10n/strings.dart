import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

/// Every word the app says, in one place, in both languages.
///
/// One interface, two implementations, and no string in a screen: a screen asks for `L10n.of(context)`
/// and reads a getter. A half-translated screen is impossible to ship by accident because a screen
/// that has not been migrated still holds Arabic literals, and the audit test in
/// test/l10n_audit_test.dart lists the migrated files and fails if one of them grows a literal back.
import '../app_info.dart';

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
}

class StringsAr extends Strings {
  const StringsAr();
  @override
  String get languageName => 'العربي';
  @override
  String get appName => 'أوتار';
  @override
  String get appTagline => 'دفتر العزف';
  @override
  String get homeQuestion => 'إيه اللي هتعمله النهاردة؟';
  @override
  String get homeAnalyseTitle => 'حلّل أغنية';
  @override
  String get homeAnalyseSubtitle => 'اختار ملف من الموبايل وشوف النبض والأكوردات';
  @override
  String get homeTunerTitle => 'الموالف';
  @override
  String get homeTunerSubtitle => 'دَوِّر أوتارك بالميكروفون';
  @override
  String get homeTabTitle => 'تاب من نوتة';
  @override
  String get homeTabSubtitle => 'بستاندرد أو دروب D أو باص أو عود، من ملف MusicXML أو MIDI';
  @override
  String get homeEarTitle => 'تدريب الأذن';
  @override
  String get homeEarSubtitle => 'خمسة مستويات، من نغمة على المدرج لحد المقام';
  @override
  String get homeBandTitle => 'الفرقة';
  @override
  String get homeBandSubtitle => 'مين ياخد إيه من الشارت: اقتراح جزء لكل عازف';
  @override
  String get homeReferenceTitle => 'المرجع';
  @override
  String get homeReferenceSubtitle => 'المقامات والسكيلز، مع الفريتبورد';
  @override
  String get homeOr => 'أو';
  @override
  String get homeTryDemo => 'جرّب المثال';
  @override
  String get homeTryDemoSubtitle => 'أغنية قصيرة محلّلة جاهزة، من غير ما تختار ملف';
  @override
  String get homeOffline => 'كل حاجة بتتحسب على الموبايل. مفيش حساب ولا إنترنت.';
  @override
  String get aboutTitle => 'عن التطبيق';
  @override
  String get aboutBuiltBy => 'اتعمل بـFlutter، من غير أي مكتبة صوت مدفوعة';
  @override
  String get aboutVersion => 'الإصدار';
  @override
  String get aboutLicence => 'الكود والبيانات مفتوحة';
  @override
  String referenceMaqamOf(String maqam, String tonic) => '$maqam من $tonic';
  @override
  String get referencePlayMaqam => 'اسمع المقام';
  @override
  String get referenceStop => 'إيقاف';
  @override
  String get referenceCentsLegend =>
      'الرقم بالسنت جنب النغمة: نص بيمول أو نص دييز، مش نغمة غربية. الجيتار بيعزف أقرب فريت، والفريت ده مش هو النغمة.';
  @override
  String get referenceRootNote => 'النغمة الأساسية';
  @override
  String get referenceScalesLegend =>
      'كل سطر: نغمات السلم، وبعدها خطواته: ك كاملة، ن نص، والرقم خطوة أكبر من الكاملة';
  @override
  String referenceScaleOf(String scale, String root) => '$scale من $root';
  @override
  String get referencePlayScale => 'اسمع السكيل';
  @override
  String get sheetAnalyseFile => 'حلّل ملف';
  @override
  String sheetBpm(String bpm, String grid) => '$bpm نبضة · $grid';
  @override
  String get sheetTempoSteady => 'إيقاع ثابت';
  @override
  String get sheetTempoUnsteady => 'إيقاع مش ثابت';
  @override
  String get sheetGridUnclear => 'الشبكة مش واضحة — دوس على النبضة وظبّطها بأذنك';
  @override
  String sheetKeyOverride(String detected) => 'التحليل قال $detected — المفتاح ده اختيارك';
  @override
  String get sheetChange => 'غيّر';
  @override
  String get sheetDegreeLegend => 'الرقم جنب الكورد درجته في المقام · ✳ كورد برّه المقام';
  @override
  String get sheetNoTabLine =>
      'التسجيل ده فيه أكوردات مش سطر واحد، والتاب بيتقرا من سطر واحد بس. الأكوردات والوزن زي ما هما تحت.';
  @override
  String get sheetSingleLineTab => 'تاب السطر الواحد';
  @override
  String get referenceTitle => 'المرجع';
  @override
  String get referenceMaqamat => 'المقامات';
  @override
  String get referenceScales => 'السكيلز';
  @override
  String get stepHalf => 'نص';
  @override
  String get stepWhole => 'كاملة';
  @override
  String get stepWholeAndHalf => 'كاملة ونص';
  @override
  String referenceLoadFailed(String error) => 'مش قادر أقرا بيانات المقامات: $error';
  @override
  String sheetBarChord(int bar) => 'كورد بار $bar';
  @override
  String sheetAnalysisSaid(String said) => 'التحليل قال $said. اختار اللي بيتعزف فعلًا.';
  @override
  String get sheetBackToAnalysis => 'رجوع للي التحليل قاله';
  @override
  String sheetLoadFailed(String error) => 'مش قادر أحمّل التحليل: $error';
  @override
  String sheetBars(int beats) => 'بار $beats';
  @override
  String get sheetCapo => 'كابو';
  @override
  String sheetCapoShape(String shape, String heard) => 'الشكل $shape · بيسمع $heard';
  @override
  String get sheetConfident => 'واثق';
  @override
  String get sheetMedium => 'متوسط';
  @override
  String get sheetUnsure => 'مش واثق';
  @override
  String get sheetPractice => 'تمرين';
  @override
  String sheetLoop(int from, int to) => 'بار $from–$to';
  @override
  String get sheetFrom => 'من';
  @override
  String get sheetTo => 'إلى';
  @override
  String get sheetLoopHint =>
      'اللوب بيرجع لأول بار في المدى. اضغط مطوّل على كورد عشان تصحّحه.';
  @override
  String sheetBar(int bar) => 'بار $bar';
  @override
  String sheetCapoShapeSounding(String sounding) => 'شكل الكابو · بيطلع $sounding';
  @override
  String get sheetChordUnderCursor => 'شكل الكورد اللي تحت المؤشر';
  @override
  String get analyseTitle => 'حلّل أغنية';
  @override
  String get analysePickPrompt => 'اختار ملف صوتي من الموبايل';
  @override
  String get analyseWorkingBeat => 'بحسب الإيقاع والكوردات…';
  @override
  String get analyseStopped => 'التحليل وقف';
  @override
  String get analyseCannotRead => 'مش عارف أقرا الملف ده';
  @override
  String get analyseCorruptHint =>
      'الملف تالف أو مش ملف صوتي. حوّله لـ MP3 أو WAV وجرّب تاني.';
  @override
  String get analyseOpeningFiles => 'بفتح ملفات الموبايل…';
  @override
  String get analyseCannotOpenFiles => 'مش قادر أفتح ملفات الموبايل';
  @override
  String get analysePickerHint =>
      'قفل التطبيق وافتحه تاني، أو جرّب تختار الملف من تطبيق الملفات.';
  @override
  String get analyseNoFile => 'مفيش ملف مختار. اضغط «اختار ملف صوتي» لما تكون جاهز.';
  @override
  String get analyseDecoding => 'بفك ترميز الملف…';
  @override
  String get analyseSilentTitle => 'الملف ده مش فيه صوت';
  @override
  String get analyseSilentHint =>
      'الملف اللي اخترته مش ملف صوت، أو مش فيه صوت جواه. جرّب ملف تاني.';
  @override
  String get analyseFormatTitle => 'مش عارف أفتح الصيغة دي';
  @override
  String analyseFormatHint(String format) =>
      'الصيغة ($format) مش مدعومة على الموبايل ده، أو الملف تالف. حوّله لـ MP3 أو M4A أو WAV وجرّب تاني.';
  @override
  String analyseLongFile(double minutes) =>
      'ملف طويل (${minutes.toStringAsFixed(1)} دقيقة). التحليل شغال، سيب التطبيق مفتوح';
  @override
  String get analyseFindingBeat => 'بدور على النبض…';
  @override
  String get analyseCannotStart => 'مش قادر أبدأ التحليل';
  @override
  String get analyseRestartHint => 'قفل التطبيق وافتحه تاني وجرّب.';
  @override
  String get analyseChords => 'بحسب الأكوردات…';
  @override
  String get analyseKeySections => 'بحدد المقام والأقسام…';
  @override
  String get analyseIncomplete => 'التحليل مكملش';
  @override
  String get analyseRetryHint => 'جرّب تاني، ولو فضل بيفشل جرّب ملف أقصر.';
  @override
  String analyseDone(double seconds) => 'خلص في ${seconds.toStringAsFixed(1)} ثانية';
  @override
  String get analyseSongDefault => 'أغنية';
  @override
  String get analyseCancelled => 'اتلغى. مفيش حاجة اتحفظت.';
  @override
  String get analyseGenericError => 'حصل خطأ';
  @override
  String analyseFileLabel(String file) => 'الملف: $file';
  @override
  String get analyseCancel => 'إلغاء';
  @override
  String get analysePickButton => 'اختار ملف صوتي';
  @override
  String get analyseRetry => 'جرّب تاني';
  @override
  String get analysePickAnother => 'اختار ملف تاني';
  @override
  String get analyseLeaveTitle => 'التحليل لسه شغال';
  @override
  String get analyseLeaveBody => 'لو خرجت دلوقتي التحليل هيتلغى، ومفيش حاجة هتتحفظ.';
  @override
  String get analyseStay => 'سيبني أكمّل';
  @override
  String get analyseLeave => 'خرج';
  @override
  String get analyseSeconds => 'ثانية';
  @override
  String analyseElapsed(double seconds) => '${seconds.toStringAsFixed(1)} ثانية';
  @override
  String get analyseTempo => 'السرعة';
  @override
  String analyseBpm(double bpm) => '${bpm.toStringAsFixed(1)} نبضة';
  @override
  String get analyseKey => 'المقام';
  @override
  String get analyseBarCount => 'عدد البارات';
  @override
  String get analyseChordsReadNote =>
      'الأكوردات مقروءة من التسجيل — الثقة جنب كل بار، مش مخفية.';
  @override
  String get decodeEmptyTitle => 'الملف فاضي';
  @override
  String get decodeEmptyHint => 'الملف اللي اخترته فاضي، مفيش فيه أي صوت. جرّب ملف تاني.';
  @override
  String get decodeSilentTitle => 'الملف طلع ساكت';
  @override
  String get decodeSilentHint => 'الملف طلع ساكت، يعني ممكن يكون تالف أو فاضي. حوّله لـ MP3 وجرّب تاني.';
  @override
  String get decodeShortTitle => 'الملف قصير أوي';
  @override
  String decodeShortHint(double seconds) =>
      'الملف أقصر من ثانية (${seconds.toStringAsFixed(2)} ثانية بس). اختار مقطع فيه كام ثانية على الأقل.';
  @override
  String get keySheetTitle => 'المفتاح والمقام';
  @override
  String get keyMinor => 'ماينور';
  @override
  String get keyMajor => 'ماچور';
  @override
  String keyDetectedSaid(String root, String mode) => 'التحليل قال $root $mode · ';
  @override
  String keyBarCount(int bars) => '$bars بار';
  @override
  String keyInMode(int inMode, int bars) => '$inMode من $bars بار جوه المقام';
  @override
  String get keyChordsOfKey => 'كوردات المفتاح ده';
  @override
  String keyChordsChanged(int count) => ' · $count كورد هيتغيّر';
  @override
  String get keyChordsUnchanged => ' · الكوردات زي ما هي';
  @override
  String get keyMaqamExplains =>
      'المقام بيغيّر السكيل والدرجات اللي كل بار واقف عليها. أرباع النغمة مالهاش كوردات متساوية، فالأسماء بتفضل زي ما التحليل سمّعها.';
  @override
  String get keyFixChordsOutside => 'صحّح كوردات مش من السكيل';
  @override
  String get keyTonic => 'القرار';
  @override
  String get keyScale => 'السكيل';
  @override
  String get keyMaqamat => 'المقامات';
  @override
  String get keyTransposeNote =>
      'المفتاح بيفسّر اللي اتسمع: نفس الكوردات، بس سكيل ودرجات تانية. الترانسبوز شغل الكابو، تحت.';
  @override
  String get keyBackToAnalysis => 'رجّع زي التحليل';
  @override
  String get keyAsAnalysed => 'زي التحليل';
  @override
  String get keyApply => 'طبّق';
  @override
  String get pdfBack => 'رجوع';
  @override
  String pdfPages(int count) => '$count صفحات · A4';
  @override
  String get pdfSaving => 'بيحفظ…';
  @override
  String get pdfSave => 'حفظ PDF';
  @override
  String get pdfSavedOnPhone => 'الـ PDF اتعمل، بس الحفظ على التليفون';
  @override
  String get tunerTitle => 'الموالف';
  @override
  String get tunerPressToStart => 'اضغط عشان تبدأ';
  @override
  String get tunerListening => 'بسمع…';
  @override
  String get tunerMicNeeded =>
      'محتاج الميكروفون عشان أسمع الوتر. من إعدادات التطبيق، فعّل الميكروفون وجرّب تاني.';
  @override
  String get tunerStopped => 'متوقف';
  @override
  String tunerFilling(int have, int of) => 'بستمع… ($have من $of)';
  @override
  String get tunerNoSound => 'مفيش صوت — قرّب الميكروفون من الوتر';
  @override
  String get tunerNoPitch => 'بسمع صوت، بس مش نغمة واضحة — اعزف وتر واحد وسيبه يرن';
  @override
  String get tunerStop => 'إيقاف';
  @override
  String get tunerStart => 'ابدأ الاستماع';
  @override
  String get tunerOpenSettings => 'افتح إعدادات التطبيق';
  @override
  String tunerMicError(String error) => 'خطأ في الميكروفون: $error';
  @override
  String tunerMicCannotOpen(String error) => 'مش قادر أفتح الميكروفون: $error';
  @override
  String tunerCents(double hz, int cents) => '$cents سنت · ${hz.toStringAsFixed(1)} هرتز';
  @override
  String get aboutCommit => 'الكوميت';
  @override
  String get aboutBuiltAt => 'وقت البناء';
  @override
  String get aboutLocalBuild => 'بناء محلي، مش من الـ CI';
  @override
  String aboutBugLine(String buildLine) =>
      'لو حصلت مشكلة، ابعت السطر ده زي ما هو:\nأوتار ${AppInfo.line} · $buildLine';
  @override
  String get settingsLanguage => 'اللغة';
  @override
  String get settingsArabic => 'عربي';
  @override
  String get settingsEnglish => 'English';
  @override
  String get settingsDark => 'الوضع الداكن';
  @override
  String get settingsLight => 'الوضع الفاتح';
  @override
  String get tabTitle => 'تاب من نوتة';
  @override
  String get tabReading => 'بقرا…';
  @override
  String get tabPickFile => 'اختار ملف النوتة';
  @override
  String tabScoreLine(String part, int notes) => '$part · $notes نوتة';
  @override
  String tabSummary(int bars, int notes, int outside) =>
      '$bars بار · $notes نوتة${outside == 0 ? '' : ' · $outside نوتة خارج المدى'}';
  @override
  String get tabLegend =>
      'التاب نص عادي بنفس صيغة الفرقة: e B G D A E، الأرقام على الخطوط، ~ للنغمة الممسوكة، | بين البارات.';
  @override
  String get tabError => 'حصل خطأ وأنا بقرا الملف. جرّب ملف تاني.';
  @override
  String get tabBadXml => 'الملف مش MusicXML صالح — مش قادر أقراه.';
  @override
  String tabWrongRoot(String root) => 'الملف نوعه $root، والمدعوم score-partwise بس.';
  @override
  String get tabNoNotes => 'الملف مفيهوش نوتات أصلًا.';
  @override
  String get tabBadMidi => 'الملف مش MIDI صالح.';
  @override
  String get tabSmpte => 'الملف بيستخدم SMPTE timecode — مش مدعوم.';
  @override
  String get tabNoNotesMidi => 'الملف مفيهوش نوتات.';
  @override
  String get tabNotAScore => 'الملف ده مش MusicXML ولا MIDI. اختار ملف .musicxml أو .xml أو .mid.';
  @override
  String get tabPictureFormat => 'صورة';
  @override
  String tabPictureHint(String format) =>
      'الـ $format ده صورة للنوتة، مش النوتة نفسها — عشان أعمل تاب محتاج النغمات نفسها مش شكلها. حوّله الأول لـ MusicXML بأداة مجانية اسمها Audiveris (بتقرا الـ PDF والصور وتطلع MusicXML)، وبعدين ارجع اختار الملف الجديد هنا.';
  @override
  String get tabZipEmpty => 'الملف المضغوط ده مش فيه نوتة جواه.';
  @override
  String get tabAccepted =>
      'بيقبل MusicXML (.musicxml أو .xml أو .mxl المضغوط) و MIDI (.mid أو .midi). الـ PDF والصور مش هتشتغل مباشرة لأنها صورة للنوتة مش النوتة.';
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
  String get arrangeProposal => 'اقتراح توزيع، مش البارت الأصلي.';
  @override
  String arrangeCapoOn(int capo) => 'كابو $capo يخلي الشكلات مفتوحة أكتر.';
  @override
  String get arrangeCapoOff => 'من غير كابو: الشكلات المفتوحة متاحة.';
  @override
  String get arrangeKeyboardRegister => 'بيتجنب نفس طبقة الكيبورد (الكيبورد بياخد من C4 لفوق).';
  @override
  String get arrangeMelodyFromTake => 'اللحن من التسجيل نفسه، منقول لمكان مريح على الزند.';
  @override
  String get arrangeLeadNoMelody =>
      'اللحن مش معروف للتسجيل ده، فالجيتار الليد بيعزف نغمات الكورد والسلم بس — مش لحن مخترع.';
  @override
  String get arrangeBassPattern =>
      'أساس النغمة على أول البار، الخامسة على التالتة، واقتراب نص-درجة قبل تغيير الكورد.';
  @override
  String get arrangeOudTuning => 'ضبط العود: C2 F2 A2 D3 G3 C4.';
  @override
  String get arrangeOudMelodyMoved => 'اللحن منقول داخل مدى العود.';
  @override
  String get arrangeOudApprox =>
      'اللحن مش معروف، فالعود بيعزف نغمات الكورد جوه المقام الأقرب — تقريبي، مش لحن.';
  @override
  String get arrangeOudChordOnly => 'اللحن مش معروف، فالعود بيعزف نغمات الكورد بس جوه مداه.';
  @override
  String get arrangePadRegister =>
      'باد في طبقة C4–C5، فوق الجيتار، عشان ميتخانقوش على نفس الطبقة.';
  @override
  String get arrangeDrumPattern =>
      'نمط 4/4: كيك على 1 و3، سنير على 2 و4، هات على الأثمن. الأقسام اللي بعد الأول بتزيد سنير في آخر البار.';
  @override
  String get arrangeVoiceFits => 'المدى الحالي مريح للغنا (D3–A4) — مفيش نقل مقترح.';
  @override
  String arrangeVoiceShift(int semis, bool up) =>
      'مقترح تنقل الأغنية ${up ? 'فوق' : 'تحت'} $semis نص-درجة عشان تبقى مريحة للصوت.';
  @override
  String get arrangeVoiceNoMelody => 'اللحن مش معروف، فمفيش اقتراح طبقة صوت — محتاجين اللحن الأول.';

  @override
  String get bandHeader => 'الفرقة';
  @override
  String get bandTitle => 'مين ياخد إيه';
  @override
  String bandSubtitle(int from, int to, int total) =>
      'اقتراح توزيع من الشارت، مش توزيع نهائي. البارات $from–$to من $total.';
  @override
  String get bandLoading => 'بيحمّل…';
  @override
  String get bandPrev => 'قبل';
  @override
  String get bandNext => 'بعد';
  @override
  String bandBeats(int bpm, String key) => '$bpm نبضة · $key';
  @override
  String get bandFooter =>
      'الاقتراحات دي مبنية على الكوردات اللي التحليل طلعها. لو الكورد غلط، الجزء كله يبقى غلط، فالتصحيح بيبدأ من الشارت.';
  @override
  String get bandSave => 'صورة';
  @override
  String get bandSavedNoPath => 'الصورة اتعملت، بس الحفظ على التليفون';
  @override
  String get roleMelody => 'اللحن';
  @override
  String get roleChordsBass => 'الكوردات والقاع';
  @override
  String get roleRhythm => 'الإيقاع';
  @override
  String get roleMelodyWords => 'اللحن والكلام';
  @override
  String get bandFluteChartOnly =>
      'التحليل مالقاش سطر أعلى واضح في المقاطع دي، فاللي تحت هو الشارت نفسه، مش بارت فلوت.';
  @override
  String bandFluteFromTake(String range, String firstChord) =>
      'السطر الأعلى من نفس التسجيل. $range أول كورد $firstChord.';
  @override
  String get bandPianoNote =>
      'كل كورد بنغماته مكتوبة: إيد شمال عند الجذر وإيد يمين حوالين C4. الانقلاب بيتكتب لما الشارت نفسه يقول باص تاني.';
  @override
  String get bandGuitarNote =>
      'الأشكال المفتوحة اللي بتتعزف: من الوتر التخين للأرفع، x يعني وتر مش بيتضرب. والسهام تحت هي اللي التحليل سمعه في التسجيل.';
  @override
  String get bandVoiceLoading =>
      'بيحمّل سطر اللحن من التسجيل… لحد ما يوصل، اللي تحت هو الشارت نفسه.';
  @override
  String get bandVoiceChartOnly =>
      'مالقاش سطر لحن واضح في التسجيل ده، فاللي تحت هو الشارت نفسه. الكورد بيتغير تحت الكلمة مش فوقها.';
  @override
  String bandVoiceFromTake(String range) => '$range والكورد بيتغير تحت الكلمة.';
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
    final head = 'مدى $instrument $low–$high.';
    final spread = 'عرض السطر $span نصف تون${outliers > 0 ? '، و$outliers نغمة شاذة بره النطاق' : ''}.';
    if (tooWide) return '$head $spread أوسع من المدى، فمحتاج تغيير المقام.';
    if (shift == 0) {
      return outside == 0 ? '$head $spread والسطر جواه زي ما هو.' : '$head $spread وفيه $outside نغمة بره المدى.';
    }
    final dir = shift > 0 ? 'أوكتاف لفوق' : 'أوكتاف لتحت';
    final times = shift.abs() > 1 ? ' ×${shift.abs()}' : '';
    final tail = outside == 0 ? '' : ' وفيه $outside نغمة بره المدى.';
    return '$head $spread السطر اتنقل $dir$times.$tail';
  }

  @override
  String instrumentName(String id) => switch (id) {
        'flute' => 'فلوت',
        'piano' => 'بيانو',
        'guitar' => 'جيتار',
        'voice' => 'غنا',
        'bass' => 'باص',
        'oud' => 'عود',
        'keyboard' => 'كيبورد',
        'percussion' => 'إيقاع',
        'leadGuitar' => 'جيتار ليد',
        'rhythmGuitar' => 'جيتار إيقاع',
        _ => id,
      };

  // ---- the tab's caveat line
  @override
  String tabCaveatLine(bool tempoUncertain, int uncertainCount) {
    final base = tempoUncertain
        ? 'نغمة ورا نغمة من التسجيل، مش نسخة من التوزيع · الوزن مش متأكد'
        : 'نغمة ورا نغمة من التسجيل، مش نسخة من التوزيع';
    if (uncertainCount == 0) return base;
    final word = uncertainCount == 1
        ? 'نغمة واحدة مش متأكدين من بدايتها'
        : uncertainCount == 2
            ? 'نغمتين مش متأكدين من بدايتهم'
            : '$uncertainCount نغمات مش متأكدين من بدايتهم';
    return '$base · $word';
  }

  // ---- note and mode names, which live in the theory tables in both scripts
  @override
  List<String> get noteNames => const ['دو', 'دو♯', 'ري', 'ري♯', 'مي', 'فا', 'فا♯', 'صول', 'صول♯', 'لا', 'لا♯', 'سي'];
  @override
  String modeName(String ar, String en) => ar;
  @override
  String modeOnTonic(String modeAr, String modeEn, String tonic, bool isMaqam) =>
      isMaqam ? 'مقام $modeAr على $tonic' : '$tonic $modeAr';

  // ---- the piano line's chord labels
  @override
  String get pianoRoot => 'أساس';
  @override
  String get pianoInv1 => 'انقلاب أول';
  @override
  String get pianoInv2 => 'انقلاب تاني';
  @override
  String get pianoInv3 => 'انقلاب تالت';
  @override
  String pianoBass(String note) => 'باص $note';

  // ---- the printed part page
  @override
  String get printHeader => 'أوتار · الفرقة';
  @override
  String get printChart => 'الشارت';
  @override
  String get printNotAPart => 'مش بارت';
  @override
  String get printFooter => 'اقتراح توزيع من الشارت، مش توزيع نهائي · أوتار';
  @override
  String get printNoName => 'بدون اسم';
  @override
  String printMeta(String key, int bpm, int from, int to, int total) =>
      '$key · $bpm نبضة · البارات $from–$to من $total';

  @override
  String get earAppName => 'أوتار';
  @override
  String get earTitle => 'تدريب الأذن';
  @override
  String earLevelTitle(int level) =>
      const ['نغمة على المدرج', 'مسافة بين نغمتين', 'نوع الكورد', 'كورد في مقام', 'المقام'][level - 1];
  @override
  String get earStreakNone => 'لسه مفيش سلسلة';
  @override
  String earStreak(int streak) => '$streak ورا بعض';
  @override
  String earScore(int right, int asked) => '$right من $asked في المستوى ده';
  @override
  String get earBack => 'رجوع';
  @override
  String earMisses(int count) => 'الغلطات ($count)';
  @override
  String get earNextQuestion => 'السؤال اللي بعده';
  @override
  String get earPlayAgain => 'اسمعها تاني';
  @override
  String get earListen => 'اسمع';
  @override
  String earRight(int streak) => 'صح. السلسلة بقت $streak.';
  @override
  String get earWrong => 'غلط. مكانها الصح متعلّم، والغلط بيصفّر السلسلة.';
  @override
  String get earTapInterval => 'دوس على المسافة من النغمة اللي سمعتها';
  @override
  String get earTapNote => 'دوس على مكان النغمة على المدرج';
  @override
  String get earListenLastMiss => 'اسمع آخر غلطة';
  @override
  String get earCorrect => 'صح';
  @override
  String earWasAnswer(String answer) => 'لأ، دي $answer';
  @override
  String get earNext => 'اللي بعده';
  @override
  String get earLevelLocked => 'المستوى اللي بعده بيفتح لما تجيب 7 من 10 هنا';
  @override
  String get earFooter =>
      'من غير مؤقت. اسمع براحتك، والغلط بيصفّر السلسلة وبيتحفظ عشان ترجع له.';
  @override
  String get earFirstNoteMarked => 'النغمة الأولى معلّمة على المدرج. دوس على التانية.';
  @override
  String earKeyMajor(String root) => 'المفتاح $root كبير';
  @override
  String get earOnce => 'مرة واحدة';
  @override
  String get earTwice => 'مرتين';
  @override
  String earTimes(int n) => '$n مرات';
  @override
  String earWeakest(String answer, String count) => 'أكتر حاجة بتغلط فيها: $answer ($count)';
  @override
  String earAnswer(String key) => key;
  @override
  String earYourAnswer(String picked) => 'جوابك كان $picked';

  @override
  String get homeRecentSongs => 'آخر التسجيلات اللي حلّلتها';
  @override
  String get analyseOnDeviceNote => 'التحليل شغال بالكامل على موبايلك بدون رفع أي ملف.';
  @override
  String get sheetBand => 'توزيع الفرقة';
  @override
  String sheetBestCapo(int capo) => 'أسهل كابو: $capo';
  @override
  String get sheetCustomChord => 'كورد مخصّص';
  @override
  String get sheetApplyChord => 'تطبيق';
  @override
  String get tunerTuning => 'الضبط';
  @override
  String get tunerMicErrorGeneric => 'حصلت مشكلة في قراءة المايك';
  @override
  String get bandVoiceRange => 'طبقة الصوت';
  @override
  String get bandVoiceBaritone => 'متوسط (باريتون)';
  @override
  String get bandVoiceTenor => 'عالي (تينور / مكتوب)';
  @override
  String get bandVoiceLow => 'أوكتاف تحت';
  @override
  String get tabCopy => 'نسخ التاب';
  @override
  String get tabCopied => 'اتنسخ التاب للحافظة';
}

class StringsEn extends Strings {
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
  String earKeyMajor(String root) => 'Key of $root major';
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
      'ثانية': 'second',
      'ثالثة كبيرة': 'major third',
      'رابعة': 'fourth',
      'خامسة': 'fifth',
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
