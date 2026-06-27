import 'package:flutter/foundation.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'logger_service.dart';

/// Wrapper around Firebase Crashlytics for non-fatal error reporting.
///
/// - Disabled in debug mode to avoid noise during development.
/// - Gracefully handles the case where Crashlytics is not configured.
/// - All errors should flow through [AppLogger] first, then here for
///   production telemetry.
class CrashlyticsService {
  CrashlyticsService._internal();

  static final CrashlyticsService instance = CrashlyticsService._internal();

  bool _isInitialized = false;

  /// Call once during app startup, AFTER Firebase.initializeApp().
  Future<void> initialize() async {
    try {
      // Disable in debug mode
      await FirebaseCrashlytics.instance
          .setCrashlyticsCollectionEnabled(!kDebugMode);
      _isInitialized = true;
      AppLogger.instance.info('Crashlytics initialized (enabled: ${!kDebugMode})');
    } catch (e) {
      _isInitialized = false;
      AppLogger.instance.warning(
        'Crashlytics not available — running without crash reporting',
        error: e,
      );
    }
  }

  /// Record a non-fatal error for Crashlytics dashboard.
  void recordError(dynamic error, StackTrace? stack, {String? reason}) {
    if (!_isInitialized || kDebugMode) return;

    try {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason ?? 'Non-fatal error',
        fatal: false,
      );
    } catch (e) {
      AppLogger.instance.debug('Failed to record Crashlytics error: $e');
    }
  }

  /// Log a message to the Crashlytics log buffer (visible in crash reports).
  void log(String message) {
    if (!_isInitialized || kDebugMode) return;

    try {
      FirebaseCrashlytics.instance.log(message);
    } catch (e) {
      // Silently fail — logging should never crash the app
    }
  }

  /// Associate a user ID with crash reports for debugging.
  void setUserIdentifier(String userId) {
    if (!_isInitialized || kDebugMode) return;

    try {
      FirebaseCrashlytics.instance.setUserIdentifier(userId);
    } catch (e) {
      AppLogger.instance.debug('Failed to set Crashlytics user ID: $e');
    }
  }
}
