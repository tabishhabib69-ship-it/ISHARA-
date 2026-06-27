// voice_guide_service.dart
// ===========================================================
// Voice Guidance Mode — accessibility narration for blind users.
//
// When enabled (Profile → Preferences → Voice Guidance), the app SPEAKS:
//   • where the user is on every screen change, with navigation hints
//   • what happens in the camera (start/stop, detected signs as they're added)
//   • key confirmations (saved, cleared, etc.)
//
// Uses the phone's on-device TTS (no API, works offline). Off by default and
// persisted in SharedPreferences.

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VoiceGuideService {
  VoiceGuideService._();
  static final VoiceGuideService instance = VoiceGuideService._();

  static const _prefKey = 'signora_voice_guidance';

  final FlutterTts _tts = FlutterTts();
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  bool _ttsReady = false;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_prefKey) ?? false;
  }

  Future<void> _ensureTts() async {
    if (_ttsReady) return;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      _ttsReady = true;
    } catch (_) {/* never crash on TTS init */}
  }

  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
    if (value) {
      await speak(
        'Voice guidance enabled. I will describe each screen and read '
        'detected signs aloud. You are on the Profile screen.',
        interrupt: true,
      );
    } else {
      try {
        await _tts.stop();
      } catch (_) {}
    }
  }

  /// Speak [text] if guidance is on. [interrupt] cuts off current speech.
  Future<void> speak(String text, {bool interrupt = true}) async {
    if (!enabled.value || text.isEmpty) return;
    await _ensureTts();
    try {
      if (interrupt) await _tts.stop();
      await _tts.speak(text);
    } catch (_) {/* ignore */}
  }

  /// Spoken description for each bottom-navigation tab.
  Future<void> announceTab(int index) async {
    const descriptions = [
      'Home screen. Shows your stats, learning progress, and recent '
          'translations. The big button in the middle starts translation. '
          'The bottom bar has five tabs: Home, Learn, Camera in the center, '
          'History, and Profile.',
      'Camera screen. Point the back camera at a hand and tap Start '
          'translation. Detected signs are added automatically and I will '
          'read each one aloud. Use the tabs above the camera to switch '
          'between English letters, Numbers, and Urdu.',
      'History screen. Your saved translations are listed here. Swipe left '
          'on an item to delete it.',
      'Learn screen. Browse sign language alphabets and numbers. Tap any '
          'sign card to see it full screen.',
      'Profile screen. Manage your account, dark mode, voice guidance, '
          'notifications, and support options.',
    ];
    if (index >= 0 && index < descriptions.length) {
      await speak(descriptions[index]);
    }
  }
}
