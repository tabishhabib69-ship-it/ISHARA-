import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Receives text shared into Signora from other apps (WhatsApp -> Share).
///
/// The text is parked until the main screen (shown after login) picks it up
/// with [consume]. Parking it means a share that launches the app cold still
/// works after splash/login. Listeners are told when new text arrives.
class IncomingShareService extends ChangeNotifier {
  IncomingShareService._();
  static final instance = IncomingShareService._();

  static const _channel = MethodChannel('com.example.signora/share');

  String? _pending;

  /// Text waiting to be shown, without taking it.
  String? get pending => _pending;

  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onText') _park(call.arguments as String?);
    });
    try {
      _park(await _channel.invokeMethod<String>('getInitialText'));
    } on MissingPluginException {
      // Not Android (or an older native build): sharing in is unavailable.
    } on PlatformException catch (e) {
      debugPrint('IncomingShareService: $e');
    }
  }

  void _park(String? text) {
    if (text == null || text.trim().isEmpty) return;
    _pending = text;
    notifyListeners();
  }

  /// Returns the parked text (if any) and clears it. Does not notify.
  String? consume() {
    final t = _pending;
    _pending = null;
    return t;
  }
}
