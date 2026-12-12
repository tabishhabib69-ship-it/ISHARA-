import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'cloud_tts_service.dart';

/// Owns all text-to-speech state and logic (cloud voice with on-device
/// fallback, pause / resume / stop, speed). UI listens to it and rebuilds.
///
/// User-facing messages (errors, hints) go through [onMessage] so this class
/// has no dependency on widgets or BuildContext.
class SpeechController extends ChangeNotifier {
  SpeechController({this.onMessage});

  void Function(String message, {bool isError})? onMessage;

  final FlutterTts _tts = FlutterTts();
  // Created only when a cloud key is configured (it owns an audio player).
  final CloudTtsService? _cloudTts =
      CloudTtsService.isKeyConfigured ? CloudTtsService() : null;
  StreamSubscription<void>? _cloudDoneSub;
  bool _disposed = false;

  bool _isSpeaking = false;
  bool _isPaused = false;
  List<String> _chunks = [];
  int _chunkIndex = 0;
  bool _isUrdu = false;
  double _rate = 0.52; // Slow=0.38, Normal=0.52, Fast=0.75

  bool get isSpeaking => _isSpeaking;
  bool get isPaused => _isPaused;
  double get rate => _rate;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setRate(double v) {
    _rate = v;
    _notify();
  }

  Future<void> init() async {
    try {
      await _initEngine();
    } catch (e) {
      // No TTS engine / plugin (e.g. tests): the app still works, just silent.
      debugPrint('SpeechController.init: $e');
    }
  }

  Future<void> _initEngine() async {
    await _tts.awaitSpeakCompletion(true);

    // Prefer Google TTS engine (best quality on Android). Silently ignored if
    // it is not installed on this device.
    await _tts.setSharedInstance(true);
    try {
      final engines = await _tts.getEngines as List?;
      const googleEngine = 'com.google.android.tts';
      if (engines != null && engines.contains(googleEngine)) {
        await _tts.setEngine(googleEngine);
      }
    } catch (_) {}

    _tts.setStartHandler(() { _isSpeaking = true; _notify(); });
    _tts.setCompletionHandler(() { _isSpeaking = false; _notify(); });
    _tts.setCancelHandler(() { _isSpeaking = false; _notify(); });
    _tts.setErrorHandler((_) { _isSpeaking = false; _notify(); });
    // Cloud playback finished → reset the speaking state.
    _cloudDoneSub = _cloudTts?.onComplete.listen((_) {
      _isSpeaking = false;
      _notify();
    });
  }

  /// Entry point: fresh start, pause (if speaking) or resume (if paused).
  Future<void> speak(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty) {
      onMessage?.call('Nothing to speak yet — sign or type some text first',
          isError: true);
      return;
    }

    if (_isSpeaking) {
      // Pause: stop engine, keep chunk position.
      await _tts.stop();
      await _cloudTts?.stop();
      _isSpeaking = false;
      _isPaused = true;
      _notify();
      return;
    }

    if (_isPaused) {
      _isPaused = false;
      _notify();
      await _speakChunks(_chunks, _chunkIndex, _isUrdu);
      return;
    }

    // Fresh start.
    final isUrdu = RegExp(r'[؀-ۿ]').hasMatch(text);
    _isUrdu = isUrdu;

    // Premium cloud TTS (no chunk/pause support — plays full text).
    final cloud = _cloudTts;
    if (cloud != null) {
      try {
        _isSpeaking = true;
        _notify();
        await cloud.speak(text, isUrdu: isUrdu);
        return; // onComplete listener resets _isSpeaking
      } catch (_) {
        _isSpeaking = false;
        _notify();
      }
    }

    // On-device: split into sentences for pause/resume support.
    _chunks = _splitIntoChunks(text);
    _chunkIndex = 0;
    _notify();
    await _speakChunks(_chunks, 0, isUrdu);
  }

  Future<void> stop() async {
    await _tts.stop();
    await _cloudTts?.stop();
    _isSpeaking = false;
    _isPaused = false;
    _chunkIndex = 0;
    _chunks = [];
    _notify();
  }

  /// Stops audio without touching state (used when the screen is closing).
  void silence() {
    _tts.stop();
  }

  // Sentence-level chunks so pause/resume loses at most one sentence.
  List<String> _splitIntoChunks(String text) {
    final chunks = <String>[];
    final regex = RegExp(r'[^.!?\n]+[.!?\n]?');
    for (final m in regex.allMatches(text)) {
      final chunk = m.group(0)!.trim();
      if (chunk.isNotEmpty) chunks.add(chunk);
    }
    return chunks.isEmpty ? [text] : chunks;
  }

  Future<void> _speakChunks(List<String> chunks, int startIndex, bool isUrdu) async {
    try {
      if (isUrdu) {
        await _setUrduVoice();
      } else {
        await _setEnglishVoice();
      }
      await _tts.setSpeechRate(_rate);
      await _tts.setPitch(1.05);
      await _tts.setVolume(1.0);

      for (int i = startIndex; i < chunks.length; i++) {
        if (_disposed || _isPaused) break;
        _isSpeaking = true;
        _chunkIndex = i;
        _notify();
        await _tts.speak(chunks[i]);
        if (_disposed || _isPaused) break;
      }

      if (!_disposed && !_isPaused) {
        _isSpeaking = false;
        _chunkIndex = 0;
        _chunks = [];
        _notify();
      }
    } catch (e) {
      if (!_disposed) {
        _isSpeaking = false;
        _isPaused = false;
        _notify();
        onMessage?.call('Could not play voice: $e', isError: true);
      }
    }
  }

  /// Best available English voice: a female Neural voice from the Google
  /// engine, else any en-US voice.
  Future<void> _setEnglishVoice() async {
    try {
      final voices = await _tts.getVoices as List?;
      if (voices != null) {
        const preferred = [
          'en-us-x-sfg#female_2-local', // Google Neural (warm female)
          'en-us-x-sfg-local',
          'en-us-x-iob-local',
          'en-US-language',
        ];
        for (final name in preferred) {
          final match = voices
              .any((v) => (v is Map && (v['name'] as String?) == name));
          if (match) {
            await _tts.setVoice({'name': name, 'locale': 'en-US'});
            return;
          }
        }
        final enVoice = voices.firstWhere(
          (v) =>
              v is Map &&
              ((v['locale'] as String?) ?? '').toLowerCase().startsWith('en-us'),
          orElse: () => null,
        );
        if (enVoice != null) {
          await _tts.setVoice({
            'name': enVoice['name'] as String,
            'locale': 'en-US',
          });
          return;
        }
      }
    } catch (_) {}
    await _tts.setLanguage('en-US');
  }

  /// Best available Urdu voice. Falls back to en-US with a hint if the Urdu
  /// voice data is not installed on this device.
  Future<void> _setUrduVoice() async {
    try {
      final available = await _tts.isLanguageAvailable('ur-PK');
      if (available == true) {
        await _tts.setLanguage('ur-PK');
        return;
      }
    } catch (_) {}
    await _tts.setLanguage('en-US');
    onMessage?.call(
      'Urdu voice not installed on this device. '
      'To enable: Settings → General Management → '
      'Language & Input → Text-to-speech → Google TTS → Install Urdu voice.',
      isError: false,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _tts.stop();
    _cloudDoneSub?.cancel();
    _cloudTts?.dispose();
    super.dispose();
  }
}
