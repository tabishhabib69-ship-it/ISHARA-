import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Saves finished translations to `users/{uid}/history` in Firestore.
class HistoryRepository {
  HistoryRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  bool get isSignedIn => _auth.currentUser != null;

  /// Throws [StateError] when nobody is signed in.
  Future<void> saveTranslation({
    required String text,
    required String language,
    required double confidence,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in');
    await _db.collection('users').doc(user.uid).collection('history').add({
      'text': text,
      'language': language,
      'confidence': (confidence * 100).round(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
