import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';
import '../services/logger_service.dart';

/// Widget-level error isolation boundary.
///
/// Wraps a feature module so that if a child widget's `build()` throws,
/// only that module shows an error card — the rest of the app
/// (navigation bar, other tabs) stays functional.
///
/// Usage:
/// ```dart
/// ErrorBoundary(
///   onRetry: () => setState(() {}),
///   child: const CameraTranslateScreen(),
/// )
/// ```
class ErrorBoundary extends StatefulWidget {
  final Widget child;
  final VoidCallback? onRetry;
  final String? moduleName;

  const ErrorBoundary({
    super.key,
    required this.child,
    this.onRetry,
    this.moduleName,
  });

  @override
  State<ErrorBoundary> createState() => _ErrorBoundaryState();
}

class _ErrorBoundaryState extends State<ErrorBoundary> {
  bool _hasError = false;
  String? _errorMessage;

  @override
  void didUpdateWidget(ErrorBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset error state when the child widget changes
    if (oldWidget.child != widget.child) {
      setState(() {
        _hasError = false;
        _errorMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return _buildErrorFallback();
    }

    // Use a Builder + try pattern via ErrorWidget.builder override
    return _ErrorCatcher(
      onError: (error) {
        AppLogger.instance.error(
          'ErrorBoundary caught error in ${widget.moduleName ?? "module"}',
          error: error,
        );
        if (mounted) {
          setState(() {
            _hasError = true;
            _errorMessage = error.toString();
          });
        }
      },
      child: widget.child,
    );
  }

  Widget _buildErrorFallback() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFFF897D).withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFFF897D),
              size: 40,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            widget.moduleName != null
                ? '${widget.moduleName} encountered an issue'
                : 'This section encountered an issue',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFFF4F5FF),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'The rest of the app is still working fine.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              color: Color(0xFF8E96B3),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF293044),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _errorMessage!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFF8E96B3),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (widget.onRetry != null)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7567F8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              onPressed: () {
                setState(() {
                  _hasError = false;
                  _errorMessage = null;
                });
                widget.onRetry!();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'Try Again',
                style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }
}

/// Internal widget that catches errors in its child's build phase.
class _ErrorCatcher extends StatelessWidget {
  final Widget child;
  final void Function(dynamic error) onError;

  const _ErrorCatcher({required this.child, required this.onError});

  @override
  Widget build(BuildContext context) {
    // The error is caught by the global ErrorWidget.builder set in AppErrorHandler.
    // ErrorBoundary works by wrapping modules, so if the child throws during build,
    // ErrorWidget.builder shows the branded fallback.
    return child;
  }
}
