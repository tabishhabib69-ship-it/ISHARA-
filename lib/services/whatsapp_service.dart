import 'package:url_launcher/url_launcher.dart';

/// Why a WhatsApp hand-off failed (shown to the user as-is).
class WhatsAppException implements Exception {
  WhatsAppException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends text to WhatsApp using WhatsApp's own link scheme.
///
/// WhatsApp has no public API to send silently, so this opens WhatsApp with the
/// message already typed; the user taps Send there. Works for any number.
class WhatsAppService {
  const WhatsAppService();

  /// Pakistan; used when a number is typed in local format (0300 1234567).
  static const defaultCountryCode = '92';

  /// Turns user input into digits-only international format, or null if it
  /// cannot be a valid phone number.
  ///   "0300-1234567"   -> "923001234567"
  ///   "+92 300 1234567" -> "923001234567"
  ///   "0092300..."      -> "92300..."
  static String? normalizeNumber(String raw,
      {String countryCode = defaultCountryCode}) {
    var d = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (d.isEmpty) return null;
    if (d.startsWith('+')) {
      d = d.substring(1);
    } else if (d.startsWith('00')) {
      d = d.substring(2);
    } else if (d.startsWith('0')) {
      d = countryCode + d.substring(1);
    } else if (d.length <= 10) {
      // Local number typed without the leading 0 (300 1234567).
      d = countryCode + d;
    }
    d = d.replaceAll('+', '');
    // E.164: at most 15 digits; anything under 8 is not a real number.
    if (!RegExp(r'^\d{8,15}$').hasMatch(d)) return null;
    return d;
  }

  /// Opens a chat with [rawNumber] with [text] pre-filled.
  Future<void> sendToNumber(String rawNumber, String text) async {
    final number = normalizeNumber(rawNumber);
    if (number == null) {
      throw WhatsAppException(
          'That phone number does not look right. Example: 0300 1234567 or +92 300 1234567');
    }
    await _open(Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}'));
  }

  /// Opens WhatsApp's own contact picker with [text] pre-filled.
  Future<void> sendViaContactPicker(String text) async {
    final encoded = Uri.encodeComponent(text);
    try {
      await _open(Uri.parse('whatsapp://send?text=$encoded'));
    } on WhatsAppException {
      // Scheme not handled — the web link still hands over to WhatsApp.
      await _open(Uri.parse('https://wa.me/?text=$encoded'));
    }
  }

  Future<void> _open(Uri uri) async {
    final bool ok;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      throw WhatsAppException(
          'Could not open WhatsApp. Is it installed on this phone?');
    }
    if (!ok) {
      throw WhatsAppException(
          'Could not open WhatsApp. Is it installed on this phone?');
    }
  }
}
