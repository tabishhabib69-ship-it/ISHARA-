import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../errors/failures.dart';
import '../services/logger_service.dart';
import '../services/crashlytics_service.dart';
import 'auth_repository.dart';

/// Firebase implementation of [AuthRepository].
///
/// This is where ALL Firebase Auth try/catch blocks live.
/// Every exception is caught here and converted into a typed [Failure].
/// The UI layer NEVER sees raw exceptions — only `Either<Failure, T>`.
class AuthRepositoryImpl implements AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _googleSignIn;

  AuthRepositoryImpl({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn();

  @override
  Future<Either<Failure, User>> signInWithEmail(
    String email,
    String password,
  ) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthFailure(message: 'Sign in failed. Please try again.'));
      }

      // Track user in Crashlytics for production debugging
      CrashlyticsService.instance.setUserIdentifier(credential.user!.uid);
      AppLogger.instance.info('User signed in: ${credential.user!.uid}');

      return Right(credential.user!);
    } on FirebaseAuthException catch (e) {
      AppLogger.instance.error('Email sign-in failed', error: e);
      return Left(AuthFailure.fromCode(e.code));
    } catch (e, stack) {
      AppLogger.instance.error('Unexpected sign-in error', error: e, stackTrace: stack);
      CrashlyticsService.instance.recordError(e, stack, reason: 'signInWithEmail');
      return Left(UnknownFailure(message: 'Sign in failed. Please try again.', originalError: e));
    }
  }

  @override
  Future<Either<Failure, User>> signUpWithEmail(
    String name,
    String email,
    String password,
  ) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) {
        return const Left(AuthFailure(message: 'Account creation failed. Please try again.'));
      }

      // Save user profile to Firestore
      await _firestore.collection('users').doc(credential.user!.uid).set({
        'uid': credential.user!.uid,
        'name': name,
        'email': email,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Update display name in Firebase Auth
      await credential.user!.updateDisplayName(name);

      CrashlyticsService.instance.setUserIdentifier(credential.user!.uid);
      AppLogger.instance.info('User registered: ${credential.user!.uid}');

      return Right(credential.user!);
    } on FirebaseAuthException catch (e) {
      AppLogger.instance.error('Email sign-up failed', error: e);
      return Left(AuthFailure.fromCode(e.code));
    } catch (e, stack) {
      AppLogger.instance.error('Unexpected sign-up error', error: e, stackTrace: stack);
      CrashlyticsService.instance.recordError(e, stack, reason: 'signUpWithEmail');
      return Left(UnknownFailure(message: 'Registration failed. Please try again.', originalError: e));
    }
  }

  @override
  Future<Either<Failure, User>> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        // On the web, google_sign_in needs a separate OAuth client id; Firebase's
        // own popup flow works with the web config alone.
        final cred = await _auth.signInWithPopup(GoogleAuthProvider());
        if (cred.user == null) {
          return const Left(AuthFailure(message: 'Google Sign-In failed. Please try again.'));
        }
        return Right(cred.user!);
      }

      final googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        // User cancelled the sign-in flow
        return const Left(AuthFailure(
          message: 'Google Sign-In was cancelled.',
          errorCode: 'cancelled',
        ));
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential = await _auth.signInWithCredential(credential);

      if (userCredential.user == null) {
        return const Left(AuthFailure(message: 'Google Sign-In failed. Please try again.'));
      }

      CrashlyticsService.instance.setUserIdentifier(userCredential.user!.uid);
      AppLogger.instance.info('User signed in via Google: ${userCredential.user!.uid}');

      return Right(userCredential.user!);
    } on FirebaseAuthException catch (e) {
      AppLogger.instance.error('Google sign-in failed', error: e);
      return Left(AuthFailure.fromCode(e.code));
    } catch (e, stack) {
      AppLogger.instance.error('Unexpected Google sign-in error', error: e, stackTrace: stack);
      CrashlyticsService.instance.recordError(e, stack, reason: 'signInWithGoogle');
      return Left(UnknownFailure(message: 'Google Sign-In failed. Please try again.', originalError: e));
    }
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    try {
      await Future.wait([
        _auth.signOut(),
        _googleSignIn.signOut(),
      ]);
      AppLogger.instance.info('User signed out');
      return const Right(null);
    } catch (e, stack) {
      AppLogger.instance.error('Sign-out failed', error: e, stackTrace: stack);
      CrashlyticsService.instance.recordError(e, stack, reason: 'signOut');
      return Left(UnknownFailure(message: 'Failed to sign out. Please try again.', originalError: e));
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      AppLogger.instance.info('Password reset email sent to: $email');
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      AppLogger.instance.error('Password reset failed', error: e);
      return Left(AuthFailure.fromCode(e.code));
    } catch (e, stack) {
      AppLogger.instance.error('Unexpected password reset error', error: e, stackTrace: stack);
      CrashlyticsService.instance.recordError(e, stack, reason: 'sendPasswordResetEmail');
      return Left(UnknownFailure(message: 'Failed to send reset email.', originalError: e));
    }
  }

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required Function(String verificationId, int? resendToken) codeSent,
    required Function(FirebaseAuthException exception) verificationFailed,
  }) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // This only happens on Android when auto-verifying
          AppLogger.instance.info('Phone verification completed automatically');
        },
        verificationFailed: (FirebaseAuthException e) {
          AppLogger.instance.error('Phone verification failed', error: e);
          verificationFailed(e);
        },
        codeSent: (String verificationId, int? resendToken) {
          AppLogger.instance.info('OTP code sent to $phoneNumber');
          codeSent(verificationId, resendToken);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          AppLogger.instance.info('OTP auto-retrieval timeout');
        },
      );
    } catch (e, stack) {
      AppLogger.instance.error('Phone auth initialization failed', error: e, stackTrace: stack);
      rethrow;
    }
  }

  @override
  Future<Either<Failure, User>> signInWithCredential(AuthCredential credential) async {
    try {
      final userCredential = await _auth.signInWithCredential(credential);
      if (userCredential.user == null) {
        return const Left(AuthFailure(message: 'Phone sign-in failed.'));
      }
      AppLogger.instance.info('User signed in via Phone: ${userCredential.user!.uid}');
      return Right(userCredential.user!);
    } on FirebaseAuthException catch (e) {
      AppLogger.instance.error('Phone sign-in failed', error: e);
      return Left(AuthFailure.fromCode(e.code));
    } catch (e, stack) {
      AppLogger.instance.error('Unexpected phone sign-in error', error: e, stackTrace: stack);
      return Left(UnknownFailure(message: 'Sign in failed.', originalError: e));
    }
  }

  @override
  Either<Failure, User?> getCurrentUser() {
    try {
      return Right(_auth.currentUser);
    } catch (e) {
      AppLogger.instance.error('Failed to get current user', error: e);
      return Left(UnknownFailure(message: 'Failed to get user session.', originalError: e));
    }
  }
}
