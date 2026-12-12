import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

/// Result of turning sign words into a sentence.
class SentenceResult {
  const SentenceResult(this.text, {required this.usedAi, this.aiError});
  final String text;

  /// Why the AI step failed (null when it worked or was not attempted).
  final String? aiError;

  /// True when the failure looks like "AI not enabled for this Firebase project".
  bool get aiNotEnabled {
    final e = (aiError ?? '').toLowerCase();
    return e.contains('permission') || e.contains('not enabled') || e.contains('has not been used');
  }

  /// false = the offline rule-based fallback produced this (no internet, AI
  /// not enabled, or the request failed).
  final bool usedAi;
}

/// Turns the words recognised from signs ("I school go") into one natural
/// sentence ("I am going to school."). No model training involved: a pretrained
/// language model does the grammar; a simple rule-based version is the offline
/// fallback so the button always does *something* useful.
class SentenceService {
  SentenceService({GenerativeModel? model}) : _model = model;

  /// Gemini model used through Firebase AI Logic (no API key in the app).
  static const modelName = 'gemini-3.5-flash-lite';
  static const _timeout = Duration(seconds: 8);

  GenerativeModel? _model;

  static const _instructions = '''
You convert words recognised from sign language (Pakistan Sign Language or ASL) into ONE natural sentence.
The words are in sign order, which is often different from normal grammar, and some may be misrecognised.
Rules:
- Use ONLY the given words. You may add small function words (is, am, the, to, کا, کو, ہے ...), fix word order and tense, and add punctuation.
- Do not add new facts, names or extra sentences.
- If the words are Urdu script, answer in Urdu script. If English, answer in English.
- If the words already form a sentence, only fix punctuation and capitalisation.
- Output the sentence only. No quotes, no explanation.''';

  Future<SentenceResult> build(String raw) async {
    final words = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (words.isEmpty) return const SentenceResult('', usedAi: false);
    String? error;
    try {
      final model = _model ??= FirebaseAI.googleAI().generativeModel(
        model: modelName,
        systemInstruction: Content.system(_instructions),
        generationConfig: GenerationConfig(temperature: 0.2, maxOutputTokens: 120),
      );
      final res = await model
          .generateContent([Content.text('Words: $words')]).timeout(_timeout);
      final text = _clean(res.text);
      if (text.isNotEmpty) return SentenceResult(text, usedAi: true);
    } catch (e) {
      error = '$e';
      debugPrint('SentenceService AI failed, using fallback: $e');
    }
    return SentenceResult(ruleBased(words), usedAi: false, aiError: error);
  }

  static const _quoteChars = {'"', "'", '“', '”', '‘', '’'};

  static String _clean(String? t) {
    var s = (t ?? '').trim();
    while (s.isNotEmpty && _quoteChars.contains(s[0])) {
      s = s.substring(1);
    }
    while (s.isNotEmpty && _quoteChars.contains(s[s.length - 1])) {
      s = s.substring(0, s.length - 1);
    }
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static final _urdu = RegExp(r'[؀-ۿ]');
  static final _questionStart = RegExp(
      r'^(what|where|when|why|how|who|which|کیا|کہاں|کب|کیوں|کیسے|کون|کس)(\s|$)',
      caseSensitive: false);

  /// Offline fallback: tidy spacing, capitalise, and end with punctuation.
  @visibleForTesting
  static String ruleBased(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (s.isEmpty) return s;
    final urdu = _urdu.hasMatch(s);
    if (!urdu) s = s[0].toUpperCase() + s.substring(1);
    if (!RegExp(r'[.!?۔؟]$').hasMatch(s)) {
      final q = _questionStart.hasMatch(s);
      s += urdu ? (q ? '؟' : '۔') : (q ? '?' : '.');
    }
    return s;
  }
}
