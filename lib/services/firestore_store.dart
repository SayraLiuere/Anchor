import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'cloud_sync.dart';

/// Firestore behind [CloudStore] (docs/database_design.html). Used only when
/// Firebase is configured (google-services.json in the Android build).
class FirestoreCloudStore implements CloudStore {
  /// Starts Firebase; false when this build has no Firebase project, in
  /// which case cloud sync is simply unavailable and the app runs on-device.
  static Future<bool> init() async {
    try {
      await Firebase.initializeApp();
      return true;
    } catch (_) {
      return false;
    }
  }

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> _user(String uid) => _db.collection('users').doc(uid);

  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  @override
  Future<String> signIn(String code, String pin) async {
    try {
      final c = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: codeToEmail(code), password: pin);
      return c.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw CloudError(switch (e.code) {
        'network-request-failed' => 'No internet connection. Try again when you are online.',
        'too-many-requests' => 'Too many tries. Wait a few minutes and try again.',
        'user-disabled' => 'This code has been switched off. Please contact the researcher.',
        _ => 'Code or PIN not recognised. Check them with the researcher.',
      });
    }
  }

  @override
  Future<void> signOut() => FirebaseAuth.instance.signOut();

  @override
  Future<Map<String, dynamic>?> getUser(String uid) async => (await _user(uid).get()).data();

  /// Merges into the user document; adds created_at the first time.
  @override
  Future<void> setUser(String uid, Map<String, dynamic> data) async {
    final ref = _user(uid);
    final exists = (await ref.get()).exists;
    await ref.set({
      ...data,
      if (!exists) 'created_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<Map<String, Map<String, dynamic>>> getAll(String uid, String collection) async {
    final q = await _user(uid).collection(collection).get();
    return {for (final d in q.docs) d.id: d.data()};
  }

  @override
  Future<void> put(String uid, String collection, String id, Map<String, dynamic> data) async {
    try {
      await _user(uid).collection(collection).doc(id).set(data);
    } on FirebaseException catch (e) {
      // A saved day is final (rules refuse updates). If an earlier upload of
      // this day reached the server after a timeout, it is already there.
      if (collection == 'daily' && e.code == 'permission-denied') return;
      rethrow;
    }
  }

  @override
  Future<void> delete(String uid, String collection, String id) =>
      _user(uid).collection(collection).doc(id).delete();
}

/// A message fit to show the participant.
class CloudError implements Exception {
  CloudError(this.message);
  final String message;
  @override
  String toString() => message;
}
