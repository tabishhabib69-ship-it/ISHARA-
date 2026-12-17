import 'dart:ui';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';
import '../services/logger_service.dart';
import '../services/crashlytics_service.dart';

/// Global error handler that replaces Flutter's Red Screen of Death
/// with a branded, user-friendly error UI and catches async errors.
///
/// Must be called BEFORE [runApp] in `main.dart`.
class AppErrorHandler {
  AppErrorHandler._();

  /// Initialize all global error catching hooks.
  static void initialize() {
    // 1. Replace the Red Screen of Death with a branded error widget
    ErrorWidget.builder = _buildErrorWidget;

    // 2. Catch Flutter framework errors (widget build failures, layout errors)
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      AppLogger.instance.error(
        'Flutter Framework Error',
        error: details.exception,
        stackTrace: details.stack,
      );
      CrashlyticsService.instance.recordError(
        details.exception,
        details.stack,
        reason: 'FlutterError.onError',
      );
    };

    // 3. Catch async errors that escape to the platform dispatcher
    PlatformDispatcher.instance.onError = (error, stack) {
      AppLogger.instance.error(
        'Uncaught Platform Error',
        error: error,
        stackTrace: stack,
      );
      CrashlyticsService.instance.recordError(
        error,
        stack,
        reason: 'PlatformDispatcher.onError',
      );
      return true; // Handled — don't terminate the app
    };
  }

  /// Branded error widget that replaces the ugly red screen.
  static Widget _buildErrorWidget(FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF10172A),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Error Icon with gradient background
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFFFF897D).withValues(alpha: 0.1),
                        const Color(0xFFFF897D).withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                  child: const Icon(
                    Icons.bug_report_rounded,
                    color: Color(0xFFFF897D),
                    size: 48,
                  ),
                ),

                const SizedBox(height: 24),

                const Text(
                  'Something went wrong',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF4F5FF),
                    decoration: TextDecoration.none,
                  ),
                ),

                const SizedBox(height: 12),

                const Text(
                  'Ishara encountered an unexpected error.\nOur team has been notified.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 14,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF8E96B3),
                    height: 1.5,
                    decoration: TextDecoration.none,
                  ),
                ),

                const SizedBox(height: 32),

                // Technical detail (debug only)
                if (details.exceptionAsString().isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF293044),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      details.exceptionAsString(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.normal,
                        color: Color(0xFF8E96B3),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
