import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../errors/failures.dart';

/// Abstract contract for authentication operations.
///
/// Every method returns `Either<Failure, T>` — the UI is FORCED
/// to handle both the error and success cases before accessing data.
///
/// This is the "Either Pattern" that separates professional apps
/// from amateur ones. The UI never sees raw exceptions.
abstract class AuthRepository {
  /// Sign in with email and password.
  /// Returns [User] on success, [AuthFailure] on failure.
  Future<Either<Failure, User>> signInWithEmail(String email, String password);

  /// Register a new user with name, email, and password.
  /// Returns [User] on success, [AuthFailure] on failure.
  Future<Either<Failure, User>> signUpWithEmail(
    String name,
    String email,
    String password,
  );

  /// Sign in with Google OAuth.
  /// Returns [User] on success, [AuthFailure] on failure.
  Future<Either<Failure, User>> signInWithGoogle();

  /// Sign out the current user.
  /// Returns void on success, [Failure] on failure.
  Future<Either<Failure, void>> signOut();

  /// Send a password reset email.
  Future<Either<Failure, void>> sendPasswordResetEmail(String email);

  /// Verify phone number for Phone Auth.
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required Function(String, int?) codeSent,
    required Function(FirebaseAuthException) verificationFailed,
  });

  /// Sign in with an AuthCredential (used for Phone Auth).
  Future<Either<Failure, User>> signInWithCredential(AuthCredential credential);

  /// Get the currently authenticated user.
  /// Returns null if no user is signed in.
  Either<Failure, User?> getCurrentUser();
}
