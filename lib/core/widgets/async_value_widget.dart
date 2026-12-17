import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

/// A smart wrapper that enforces the 4-state pattern for async data:
/// **Empty**, **Loading**, **Error**, **Success**.
///
/// Replaces raw FutureBuilder/StreamBuilder usage by ensuring every
/// state is properly handled with Ishara-branded defaults.
///
/// Usage with FutureBuilder:
/// ```dart
/// FutureBuilder<List<Translation>>(
///   future: _loadHistory(),
///   builder: (context, snapshot) => AsyncValueWidget<List<Translation>>(
///     snapshot: snapshot,
///     dataBuilder: (data) => HistoryList(data: data),
///     onRetry: () => setState(() {}),
///   ),
/// )
/// ```
class AsyncValueWidget<T> extends StatelessWidget {
  final AsyncSnapshot<T> snapshot;
  final Widget Function(T data) dataBuilder;
  final VoidCallback? onRetry;
  final Widget Function()? loadingBuilder;
  final Widget Function(String error)? errorBuilder;
  final Widget Function()? emptyBuilder;
  final bool Function(T data)? isEmpty;

  const AsyncValueWidget({
    super.key,
    required this.snapshot,
    required this.dataBuilder,
    this.onRetry,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.isEmpty,
  });

  @override
  Widget build(BuildContext context) {
    // STATE 1: Error
    if (snapshot.hasError) {
      if (errorBuilder != null) {
        return errorBuilder!(snapshot.error.toString());
      }
      return _defaultErrorWidget(snapshot.error.toString());
    }

    // STATE 2: Loading
    if (snapshot.connectionState == ConnectionState.waiting) {
      if (loadingBuilder != null) {
        return loadingBuilder!();
      }
      return _defaultLoadingWidget();
    }

    // STATE 3: Empty
    if (!snapshot.hasData || snapshot.data == null) {
      if (emptyBuilder != null) {
        return emptyBuilder!();
      }
      return _defaultEmptyWidget();
    }

    // Check custom emptiness (e.g., empty list)
    if (isEmpty != null && isEmpty!(snapshot.data as T)) {
      if (emptyBuilder != null) {
        return emptyBuilder!();
      }
      return _defaultEmptyWidget();
    }

    // STATE 4: Success
    return dataBuilder(snapshot.data as T);
  }

  Widget _defaultLoadingWidget() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF7567F8)),
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Loading...',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 14,
                color: Color(0xFF8E96B3),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultErrorWidget(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFF897D).withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: Color(0xFFFF897D),
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Something went wrong',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFFF4F5FF),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                color: Color(0xFF8E96B3),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7567F8),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  'Try Again',
                  style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _defaultEmptyWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inbox_rounded,
              size: 48,
              color: const Color(0xFF8E96B3).withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'Nothing here yet',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFFF4F5FF),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Data will appear once available.',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 13,
                color: Color(0xFF8E96B3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
