import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

/// What Gemini thinks a short signing clip says.
class AiSignResult {
  const AiSignResult({
    this.sign = '',
    this.english = '',
    this.urdu = '',
    this.confidence = 'low',
    this.description = '',
    this.error,
  });
  final String sign;
  final String english;
  final String urdu;
  final String confidence; // high | medium | low
  final String description;
  final String? error;

  bool get ok => error == null && (english.isNotEmpty || urdu.isNotEmpty);
}

/// "AI Sign" (beta): for signs that no on-device model knows. A short video is
/// sent to Gemini (through Firebase AI Logic - no API key in the app), which
/// describes the hand movement and says what it most likely means. It is a best
/// guess, so the UI always shows it as such.
class AiSignService {
  // Tried in order; the first one this project can use wins.
  static const models = [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash',
    'gemini-flash-lite-latest',
    'gemini-flash-latest',
  ];
  static const _timeout = Duration(seconds: 25);


  static String _instructions(bool psl) => '''
You are an expert interpreter of ${psl ? 'Pakistan Sign Language (PSL)' : 'American Sign Language (ASL)'}.
You get a short video of ONE person signing. Work out the single word or short phrase being signed.
Look at handshape, palm orientation, location (face, chest, neutral space), movement and any facial expression.
Reply ONLY with JSON in this exact shape:
{"sign":"<the word/phrase in English, lower case>","english":"<short natural English meaning>","urdu":"<same meaning in Urdu script>","confidence":"high|medium|low","description":"<one short sentence describing the hand movement you saw>"}
Rules:
- If no hand or no clear sign is visible, set sign to "" and confidence to "low".
- Never invent a sign. If unsure, give your best guess with confidence "low".
- Keep every field short.''';

  GenerativeModel _make(bool psl, String name) => FirebaseAI.googleAI().generativeModel(
        model: name,
        systemInstruction: Content.system(_instructions(psl)),
        generationConfig: GenerationConfig(
          temperature: 0.2,
          maxOutputTokens: 1024,
          responseMimeType: 'application/json',
        ),
      );

  Future<AiSignResult> interpret(Uint8List video, {required bool psl}) async {
    String last = '';
    for (final name in models) {
      try {
        final res = await _make(psl, name).generateContent([
          Content.multi([
            InlineDataPart('video/mp4', video),
            TextPart('What sign is this?'),
          ])
        ]).timeout(_timeout);
        return _parse(res.text);
      } catch (e) {
        last = '$e';
        debugPrint('AiSignService $name failed: $e');
        final s = last.toLowerCase();
        // Problems that every model would hit the same way: stop. Anything
        // else (model retired / not available / bad request) -> next model.
        if (s.contains('permission') || s.contains('app check') || s.contains('api key') ||
            s.contains('quota') || s.contains('429') || s.contains('timeout') ||
            s.contains('socket') || s.contains('network')) {
          break;
        }
      }
    }
    final s = last.toLowerCase();
    final why = s.contains('permission') || s.contains('not enabled') || s.contains('has not been used') || s.contains('403')
        ? 'AI is not enabled for this project yet (Firebase AI Logic).'
        : s.contains('quota') || s.contains('429')
            ? 'AI limit reached for now. Try again in a minute.'
            : s.contains('timeout')
                ? 'AI took too long. Check your internet and try again.'
                : 'AI is unavailable right now.';
    final detail = last.length > 220 ? last.substring(0, 220) : last;
    return AiSignResult(error: '$why\n\nDetails: $detail');
  }

  static AiSignResult _parse(String? raw) {
    var t = (raw ?? '').trim();
    if (t.startsWith('```')) {
      t = t.replaceAll(RegExp(r'^```[a-z]*\s*|\s*```$'), '').trim();
    }
    try {
      final m = jsonDecode(t) as Map<String, dynamic>;
      String s(String k) => (m[k] ?? '').toString().trim();
      final conf = s('confidence').toLowerCase();
      return AiSignResult(
        sign: s('sign'),
        english: s('english'),
        urdu: s('urdu'),
        confidence: const {'high', 'medium', 'low'}.contains(conf) ? conf : 'low',
        description: s('description'),
      );
    } catch (_) {
      return const AiSignResult(error: 'Could not understand the AI reply. Please try again.');
    }
  }
}
