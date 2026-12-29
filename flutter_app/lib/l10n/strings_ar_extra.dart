import 'strings.dart';

mixin StringsArExtra on Strings {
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
  String earKeyMajor(String root) => 'السلم $root كبير — بيسمعك كورد القرار (1) الأول ثم كورد السؤال';
  @override
  String earKeyMinor(String root) => 'السلم $root صغير (نهاوند) — بيسمعك كورد القرار (1) الأول ثم كورد السؤال';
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
  String get sheetMetronome => 'ميترونوم';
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

  @override
  String get homeAudioTabTitle => 'تاب من الصوت';
  @override
  String get homeAudioTabSubtitle => 'سجّل عزفك أو دندن أو اختار ملف صوت واحصل على تاب تفاعلي كامل';
  @override
  String get audioTabTitle => 'تاب من الصوت';
  @override
  String get audioTabSubtitle => 'استخراج التاب أون-ديفايس (جيتار · عود · باص) مع تشغيل تفاعلي ورقبة حية';
  @override
  String get audioTabRecord => 'سجّل بالمايك';
  @override
  String get audioTabStopRecord => 'إيقاف وتحويل لتاب';
  @override
  String get audioTabPickFile => 'اختار ملف صوت';
  @override
  String get audioTabDemo => 'جرّب ريف جاهز';
  @override
  String get audioTabModeMelody => 'لحن صولو';
  @override
  String get audioTabModePoly => 'جيتار وكوردات';
  @override
  String get audioTabPosAuto => 'تلقائي';
  @override
  String get audioTabPosOpen => 'مفتوح 0–4';
  @override
  String get audioTabPosMid => 'وسط 4–9';
  @override
  String get audioTabPosHigh => 'عالي 7–12';
  @override
  String get audioTabOctave => 'أوكتاف';
  @override
  String get audioTabSensitivity => 'الحساسية';
  @override
  String get audioTabTranscribing => 'بيحلل النغمات ويبني التاب…';
  @override
  String get audioTabNoNotes => 'مالقيناش نغمات واضحة — قرّب من المايك أو زوّد الحساسية وجرّب تاني.';
  @override
  String get audioTabPlayTab => 'شغّل التاب';
  @override
  String get audioTabStopTab => 'إيقاف';
  @override
  String get audioTabLoop => 'تكرار';
  @override
  String get audioTabViewVisual => 'رقبة وتاب';
  @override
  String get audioTabViewAscii => 'نص ASCII';
  @override
  String get audioTabMoveString => 'انقل لوتر تاني';
  @override
  String get audioTabDeleteNote => 'احذف';
  @override
  String get audioTabAudition => 'اسمع';
  @override
  String get audioTabTapHint => 'دوس على أي رقم في التاب عشان تسمعه أو تنقله لوتر أسهل على إيدك.';
  @override
  String get audioTabExtractFromSong => 'تاب الصوت';
  @override
  String audioTabStats(int notes, int bpm, int bars) => '$notes نغمة · $bpm BPM · $bars بار';
  @override
  String audioTabSelectedNote(String noteName, String stringLabel, int fret) =>
      '$noteName · وتر $stringLabel · فريت $fret';
}
