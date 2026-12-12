import 'package:flutter/services.dart';

/// Opens Android's normal share sheet for plain text, so the text can go to any
/// app that accepts it (SMS, Telegram, email, Notes...).
class ShareTextService {
  static const _channel = MethodChannel('com.example.signora/share');

  /// Returns false if the share sheet could not be opened.
  static Future<bool> shareWithChooser(String text) async {
    try {
      // No package -> the native side shows the system chooser.
      return await _channel.invokeMethod<bool>(
              'shareToApp', {'package': null, 'text': text}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
