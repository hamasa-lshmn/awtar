import '../app_info.dart';
import 'strings.dart';
import 'strings_ar_extra.dart';

class StringsAr extends Strings with StringsArExtra {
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
}
