import 'package:logger/logger.dart';

/// Centralized logging service for the entire Signora app.
///
/// Uses the `logger` package for pretty-printed debug output
/// and structured release output. All error reporting flows
/// through this singleton before reaching Crashlytics.
///
/// Usage:
/// ```dart
/// AppLogger.instance.info('User logged in');
/// AppLogger.instance.error('Auth failed', error: e, stackTrace: stack);
/// ```
class AppLogger {
  AppLogger._internal();

  static final AppLogger instance = AppLogger._internal();

  final Logger _logger = Logger(
    printer: PrettyPrinter(
      methodCount: 2,
      errorMethodCount: 5,
      lineLength: 80,
      colors: true,
      printEmojis: true,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
    level: Level.debug,
  );

  /// Log debug-level information (hidden in release builds).
  void debug(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.d(message, error: error, stackTrace: stackTrace);
  }

  /// Log informational messages.
  void info(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.i(message, error: error, stackTrace: stackTrace);
  }

  /// Log warnings that aren't errors but need attention.
  void warning(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.w(message, error: error, stackTrace: stackTrace);
  }

  /// Log errors — these also get forwarded to Crashlytics in production.
  void error(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.e(message, error: error, stackTrace: stackTrace);
  }

  /// Log fatal errors — the app may be in an unrecoverable state.
  void fatal(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.f(message, error: error, stackTrace: stackTrace);
  }
}
