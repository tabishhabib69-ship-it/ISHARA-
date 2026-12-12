import '../screens/word_signs_tab.dart';
import 'word_labels.dart';

/// One piece of a message shown in sign language.
sealed class SignStep {
  const SignStep(this.text);

  /// The original word(s) this step stands for.
  final String text;
}

/// A word the app knows: shown as the animated hand demo.
class WordSignStep extends SignStep {
  const WordSignStep(super.text, this.demo);
  final WordDemo demo;
}

/// A word the app has no sign for: spelled out letter by letter.
class FingerSpellStep extends SignStep {
  const FingerSpellStep(super.text, this.letters);

  /// (character, asset image path) for each letter that has an image.
  final List<({String char, String asset})> letters;
}

/// Turns received text into a sequence of signs.
///
/// Known words (the PSL + ASL word vocabularies) become animated demos;
/// everything else is fingerspelled with the letter images, so any message
/// can be shown.
class TextToSignService {
  const TextToSignService();

  /// Urdu letter → image name in assets/signs (same table as the Learn tab).
  static const urduLetterImages = {
    'ا': 'aliph', 'ب': 'bay', 'پ': 'pay', 'ت': 'tay',
    'ٹ': 'tayy', 'ث': 'thay', 'ج': 'jeem', 'چ': 'chay',
    'ح': 'hay', 'خ': 'khay', 'د': 'daal', 'ڈ': 'daall',
    'ذ': 'dhaal', 'ر': 'ray', 'ڑ': 'aray', 'ز': 'zay',
    'ژ': 'djay', 'س': 'seen', 'ش': 'sheen', 'ص': 'suaad',
    'ض': 'dhuaad', 'ط': 'toayn', 'ظ': 'zoe', 'ع': 'ain',
    'غ': 'ghain', 'ف': 'fay', 'ق': 'quaaf', 'ک': 'kaaf',
    'گ': 'gaaf', 'ل': 'laam', 'م': 'meem', 'ن': 'noon',
    'و': 'vao', 'ہ': 'hayy', 'ھ': 'hayy', 'ء': 'hamza',
    'ی': 'chotiyeh', 'ے': 'bari',
    // Common look-alike forms of the same letters.
    'ك': 'kaaf', 'ي': 'chotiyeh', 'ه': 'hayy', 'ۃ': 'hayy', 'ئ': 'hamza',
    'آ': 'aliph', 'أ': 'aliph', 'ں': 'noon', 'ۓ': 'bari',
  };

  static final _urduChar = RegExp(r'[؀-ۿ]');
  static final _splitter = RegExp(r'\s+');
  static const _maxPhraseWords = 3;

  /// Lower-cased text with punctuation removed (keeps letters, digits, Urdu).
  static String normalize(String w) => w
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
      .trim();

  Future<List<SignStep>> translate(String message) async {
    final psl = await WordDemoStore.load('pslw');
    final asl = await WordDemoStore.load('aslw');
    final pslIndex = _index(psl.values);
    final aslIndex = _index(asl.values);

    final tokens = message
        .split(_splitter)
        .map(normalize)
        .where((t) => t.isNotEmpty)
        .toList();

    final steps = <SignStep>[];
    var i = 0;
    while (i < tokens.length) {
      WordDemo? hit;
      var used = 1;
      // Longest phrase first ("thank you" before "thank").
      for (var n = _maxPhraseWords; n >= 1 && hit == null; n--) {
        if (i + n > tokens.length) continue;
        final phrase = tokens.sublist(i, i + n).join(' ');
        final urdu = _urduChar.hasMatch(phrase);
        hit = urdu
            ? (pslIndex[phrase] ?? aslIndex[phrase])
            : (aslIndex[phrase] ?? pslIndex[phrase]);
        if (hit != null) used = n;
      }
      final text = tokens.sublist(i, i + used).join(' ');
      steps.add(hit != null ? WordSignStep(text, hit) : _spell(text));
      i += used;
    }
    return steps;
  }

  /// word text (english name, dataset label or Urdu) → demo.
  Map<String, WordDemo> _index(Iterable<WordDemo> demos) {
    final map = <String, WordDemo>{};
    for (final d in demos) {
      map[normalize(d.word.replaceAll('_', ' '))] = d;
      map[normalize(WordLabels.english(d.word))] = d;
      final u = WordLabels.urdu(d.word);
      if (u != null) map[normalize(u)] = d;
    }
    return map;
  }

  FingerSpellStep _spell(String word) {
    final letters = <({String char, String asset})>[];
    for (final c in word.split('')) {
      final urdu = urduLetterImages[c];
      if (urdu != null) {
        letters.add((char: c, asset: 'assets/signs/$urdu.png'));
      } else if (RegExp(r'^[a-z0-9]$').hasMatch(c)) {
        letters.add((char: c.toUpperCase(), asset: 'assets/signs/$c.png'));
      }
      // Anything else (emoji, symbols, unknown scripts) has no sign: skipped.
    }
    return FingerSpellStep(word, letters);
  }
}
