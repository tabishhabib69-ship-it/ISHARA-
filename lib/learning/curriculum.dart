import '../services/tflite_service.dart';

/// Which curriculum a practised sign belongs to. Numbers share the ASL path.
enum PathLang { asl, psl }

extension PathLangX on PathLang {
  String get code => name;
  bool get isPsl => this == PathLang.psl;
  String get title => isPsl ? 'PSL' : 'ASL';
  SignLanguage get letterModel => isPsl ? SignLanguage.psl : SignLanguage.asl;
}

PathLang pathLangFor(SignLanguage l) =>
    l == SignLanguage.psl || l == SignLanguage.pslWords
        ? PathLang.psl
        : PathLang.asl;

enum LevelId { beginner, intermediate, advanced }

class LevelDef {
  final LevelId id;
  final String title;
  final String blurb;
  final List<String> signs;
  const LevelDef(this.id, this.title, this.blurb, this.signs);
}

/// Fixed, hand-authored curriculum built from the sign sets already bundled
/// with the app (same labels the Learn tab and the recognition models use).
class Curriculum {
  static const aslLetters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static final numbers = List.generate(10, (i) => '$i');

  static const pslLetters = [
    'ا', 'ب', 'پ', 'ت', 'ٹ', 'ث', 'ج', 'چ', 'ح', 'خ',
    'د', 'ڈ', 'ذ', 'ر', 'ڑ', 'ز', 'ژ', 'س', 'ش', 'ص',
    'ض', 'ط', 'ظ', 'ع', 'غ', 'ف', 'ق', 'ک', 'گ', 'ل',
    'م', 'ن', 'و', 'ہ', 'ھ', 'ء', 'ی', 'ے',
  ];

  static const pslImages = {
    'ا': 'aliph', 'ب': 'bay', 'پ': 'pay', 'ت': 'tay', 'ٹ': 'tayy',
    'ث': 'thay', 'ج': 'jeem', 'چ': 'chay', 'ح': 'hay', 'خ': 'khay',
    'د': 'daal', 'ڈ': 'daall', 'ذ': 'dhaal', 'ر': 'ray', 'ڑ': 'aray',
    'ز': 'zay', 'ژ': 'djay', 'س': 'seen', 'ش': 'sheen', 'ص': 'suaad',
    'ض': 'dhuaad', 'ط': 'toayn', 'ظ': 'zoe', 'ع': 'ain', 'غ': 'ghain',
    'ف': 'fay', 'ق': 'quaaf', 'ک': 'kaaf', 'گ': 'gaaf', 'ل': 'laam',
    'م': 'meem', 'ن': 'noon', 'و': 'vao', 'ہ': 'hayy', 'ھ': 'hayy',
    'ء': 'hamza', 'ی': 'chotiyeh', 'ے': 'bari',
  };

  static List<LevelDef> levels(PathLang lang) {
    if (lang.isPsl) {
      return [
        LevelDef(LevelId.beginner, 'Beginner', 'First 13 letters',
            pslLetters.sublist(0, 13)),
        LevelDef(LevelId.intermediate, 'Intermediate', 'Next 13 letters',
            pslLetters.sublist(13, 26)),
        LevelDef(LevelId.advanced, 'Advanced', 'Last 12 letters',
            pslLetters.sublist(26)),
      ];
    }
    final l = aslLetters.split('');
    return [
      LevelDef(LevelId.beginner, 'Beginner', 'Letters A–I', l.sublist(0, 9)),
      LevelDef(LevelId.intermediate, 'Intermediate', 'Letters J–R',
          l.sublist(9, 18)),
      LevelDef(LevelId.advanced, 'Advanced', 'Letters S–Z and numbers 0–9',
          [...l.sublist(18), ...numbers]),
    ];
  }

  /// All signs of a path, in learning order.
  static List<String> all(PathLang lang) =>
      [for (final lv in levels(lang)) ...lv.signs];

  static bool isNumber(String label) => numbers.contains(label);

  /// Model to use when practising [label].
  static SignLanguage modelFor(PathLang lang, String label) =>
      isNumber(label) && !lang.isPsl ? SignLanguage.numbers : lang.letterModel;

  static String? imagePath(PathLang lang, String label) {
    if (lang.isPsl) {
      final n = pslImages[label];
      return n == null ? null : 'assets/signs/$n.png';
    }
    return 'assets/signs/${isNumber(label) ? label : label.toLowerCase()}.png';
  }
}
