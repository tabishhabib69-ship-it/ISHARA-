import 'package:flutter/services.dart';

/// Sends text to Instagram Direct through Android's share intent. Instagram has
/// no "type a number" link like WhatsApp, so the user picks the person there.
class InstagramService {
  static const _channel = MethodChannel('com.example.signora/share');

  /// Returns false when Instagram is not installed.
  static Future<bool> shareText(String text) async {
    try {
      return await _channel.invokeMethod<bool>(
              'shareToApp', {'package': 'com.instagram.android', 'text': text}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
