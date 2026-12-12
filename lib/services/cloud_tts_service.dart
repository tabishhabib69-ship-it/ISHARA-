// cloud_tts_service.dart
// ===========================================================
// Google Cloud Text-to-Speech (premium neural voices).
//
// Calls the Cloud TTS REST API, decodes the returned base64 MP3, and plays it.
// English uses a Neural2 voice; Urdu uses the ur-PK voice. If the call fails
// (no key, no network, quota), the caller falls back to on-device TTS so the
// app never goes silent.
//
// NOTE: for production the key should live behind a backend proxy
// (e.g. a Firebase Cloud Function). For the FYP build it is kept here,
// restricted to the Cloud Text-to-Speech API + a usage quota in Google Cloud.

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:audioplayers/audioplayers.dart';

class CloudTtsService {
  // ⬇️  PASTE YOUR GOOGLE CLOUD TTS API KEY HERE
  static const String _apiKey = 'YOUR_API_KEY_HERE';

  static const String _endpoint =
      'https://texttospeech.googleapis.com/v1/text:synthesize';

  final Dio _dio = Dio();
  final AudioPlayer _player = AudioPlayer();

  /// Whether a key is set, without creating a service (and its audio player).
  static bool get isKeyConfigured =>
      _apiKey.isNotEmpty && _apiKey != 'YOUR_API_KEY_HERE';

  bool get isConfigured => isKeyConfigured;

  /// Emits when playback finishes — used to reset the UI's speaking state.
  Stream<void> get onComplete => _player.onPlayerComplete;

  /// Synthesize [text] with a premium cloud voice and play it.
  /// Throws on any network/API error so the caller can fall back to device TTS.
  Future<void> speak(String text, {required bool isUrdu}) async {
    final voice = isUrdu
        ? {'languageCode': 'ur-PK', 'name': 'ur-PK-Standard-A'}
        : {'languageCode': 'en-US', 'name': 'en-US-Neural2-F'};

    final resp = await _dio.post(
      _endpoint,
      queryParameters: {'key': _apiKey},
      data: {
        'input': {'text': text},
        'voice': voice,
        'audioConfig': {
          'audioEncoding': 'MP3',
          'speakingRate': 0.96,
          'pitch': 0.0,
        },
      },
      options: Options(
        contentType: 'application/json',
        sendTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 12),
      ),
    );

    final audioContent = resp.data is Map ? resp.data['audioContent'] : null;
    if (audioContent is! String || audioContent.isEmpty) {
      throw Exception('Cloud TTS returned no audio');
    }
    final Uint8List bytes = base64Decode(audioContent);
    await _player.stop();
    await _player.play(BytesSource(bytes));
  }

  Future<void> stop() => _player.stop();

  void dispose() {
    _player.dispose();
  }
}
