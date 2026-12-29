/// The ear-training curriculum's own words.
///
/// These are the keys a question is scored by and stored under, not the labels the screen shows:
/// the label comes from the strings file (`Strings.earAnswer`), so switching language changes what
/// he reads and never what he has already been scored on. Kept out of the screen so the audit that
/// forbids Arabic in a migrated screen still means what it says.
library;

/// The five levels, in order.
const earLevelKeys = <String>[
  'نغمة على المدرج',
  'مسافة بين نغمتين',
  'نوع الكورد',
  'كورد في مقام',
  'المقام',
];

/// Interval answers, by semitones.
const earIntervals = <int, String>{
  2: 'ثانية',
  3: 'ثالثة صغيرة',
  4: 'ثالثة كبيرة',
  5: 'رابعة',
  7: 'خامسة',
  8: 'سادسة صغيرة',
  9: 'سادسة كبيرة',
  12: 'أوكتاف',
};

/// Chord qualities.
const earQualities = <String>['كبير', 'صغير', 'ناقص', 'زائد'];

/// The maqamat the last level asks about.
const earMaqamat = <String>['نهاوند', 'حجاز', 'صبا', 'رست', 'بياتي'];

/// The answer for a press that is not an interval above the marked note.
const earNotAnInterval = 'مش مسافة من اللي فوق';
