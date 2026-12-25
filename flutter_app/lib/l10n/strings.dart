import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;

/// Every word the app says, in one place, in both languages.
///
/// One interface, two implementations, and no string in a screen: a screen asks for `L10n.of(context)`
/// and reads a getter. A half-translated screen is impossible to ship by accident because a screen
/// that has not been migrated still holds Arabic literals, and the audit test in
/// test/l10n_audit_test.dart lists the migrated files and fails if one of them grows a literal back.
import '../app_info.dart';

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

  // ---- settings
  String get settingsLanguage;
  String get settingsArabic;
  String get settingsEnglish;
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
  String get homeTabSubtitle => 'MusicXML أو MIDI، بستاندرد أو دروب D أو باص أو عود';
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
    return LanguageController(raw == 'en' ? AppLang.en : AppLang.ar);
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

  static TextDirection directionOf(BuildContext context) =>
      maybeControllerOf(context)?.direction ?? TextDirection.rtl;
}
