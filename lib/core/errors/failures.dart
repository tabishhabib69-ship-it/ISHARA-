// Typed failure classes representing all possible error outcomes.
//
// These are returned via the `Either` pattern (Left side) and are
// the ONLY error types that reach the UI layer. The UI never sees
// raw exceptions — only user-friendly [Failure] objects.
//
// Usage:
// ```dart
// final result = await authRepo.signIn(email, password);
// result.fold(
//   (failure) => showError(failure.message),
//   (user) => navigateHome(),
// );
// ```

abstract class Failure {
  final String message;
  final int? statusCode;

  const Failure({required this.message, this.statusCode});

  @override
  String toString() => '$runtimeType(message: $message, statusCode: $statusCode)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is Failure &&
              runtimeType == other.runtimeType &&
              message == other.message &&
              statusCode == other.statusCode;

  @override
  int get hashCode => message.hashCode ^ (statusCode?.hashCode ?? 0);
}

/// Failure from a remote server (HTTP 4xx/5xx).
class ServerFailure extends Failure {
  const ServerFailure({required super.message, super.statusCode});
}

/// Failure due to no internet connectivity.
class NetworkFailure extends Failure {
  const NetworkFailure({
    super.message = 'No internet connection. Please check your network and try again.',
  });
}

/// Failure from Firebase Authentication or token issues.
class AuthFailure extends Failure {
  final String? errorCode;

  const AuthFailure({required super.message, this.errorCode, super.statusCode});

  /// Maps Firebase Auth error codes to user-friendly messages.
  factory AuthFailure.fromCode(String code) {
    switch (code) {
      case 'user-not-found':
        return const AuthFailure(
          message: 'No account found with this email address.',
          errorCode: 'user-not-found',
        );
      case 'wrong-password':
        return const AuthFailure(
          message: 'Incorrect password. Please try again.',
          errorCode: 'wrong-password',
        );
      case 'invalid-email':
        return const AuthFailure(
          message: 'The email address is not valid.',
          errorCode: 'invalid-email',
        );
      case 'email-already-in-use':
        return const AuthFailure(
          message: 'An account already exists with this email.',
          errorCode: 'email-already-in-use',
        );
      case 'weak-password':
        return const AuthFailure(
          message: 'The password is too weak. Use at least 6 characters.',
          errorCode: 'weak-password',
        );
      case 'too-many-requests':
        return const AuthFailure(
          message: 'Too many attempts. Please wait a moment and try again.',
          errorCode: 'too-many-requests',
        );
      case 'operation-not-allowed':
        return const AuthFailure(
          message: 'This sign-in method is not enabled.',
          errorCode: 'operation-not-allowed',
        );
      case 'invalid-credential':
        return const AuthFailure(
          message: 'Invalid credentials. Please check your email and password.',
          errorCode: 'invalid-credential',
        );
      case 'account-exists-with-different-credential':
        return const AuthFailure(
          message: 'An account already exists with a different sign-in method.',
          errorCode: 'account-exists-with-different-credential',
        );
      case 'user-disabled':
        return const AuthFailure(
          message: 'This account has been disabled. Contact support.',
          errorCode: 'user-disabled',
        );
      case 'network-request-failed':
        return const AuthFailure(
          message: 'Network error. Please check your connection.',
          errorCode: 'network-request-failed',
        );
      default:
        return AuthFailure(
          message: 'Authentication failed. Please try again.',
          errorCode: code,
        );
    }
  }
}

/// Failure from local storage/cache operations.
class CacheFailure extends Failure {
  const CacheFailure({
    super.message = 'Failed to access local data. Please try again.',
  });
}

/// Catch-all for unexpected errors that don't fit other categories.
class UnknownFailure extends Failure {
  final dynamic originalError;

  const UnknownFailure({
    super.message = 'An unexpected error occurred. Please try again.',
    this.originalError,
  });
}
