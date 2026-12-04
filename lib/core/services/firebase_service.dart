import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import 'package:flutter/foundation.dart';

class FirebaseService extends GetxService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  final Rxn<User> currentUser = Rxn<User>();
  StreamSubscription<User?>? _authSubscription;

  Future<FirebaseService> init() async {
    await _authSubscription?.cancel();
    _authSubscription = _auth.userChanges().listen((user) {
      currentUser.value = user;
    });

    // Ensure we have a user
    if (_auth.currentUser == null) {
      try {
        await _auth.signInAnonymously();
      } catch (e) {
        if (e.toString().contains('CONFIGURATION_NOT_FOUND')) {
          debugPrint(
            'CRITICAL: Anonymous Authentication is DISABLED in Firebase Console.',
          );
        } else {
          debugPrint('Firebase Anonymous Sign-In Error: $e');
        }
      }
    }

    return this;
  }

  // --- Favorites Sync ---

  Future<void> syncFavoritesToCloud(
    List<Map<String, dynamic>> favorites,
  ) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      await _db.collection('users').doc(uid).set({
        'favorites': favorites,
        'last_updated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Firestore Sync Error: $e');
    }
  }

  Future<List<Map<String, dynamic>>?> fetchFavoritesFromCloud() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;

    try {
      // A cached missing document is not proof that the server has no favorites.
      // Local favorites already have their own durable cache.
      final doc = await _db
          .collection('users')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      if (!doc.exists || !(doc.data()?.containsKey('favorites') ?? false)) {
        return [];
      }
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data.containsKey('favorites')) {
          final List<dynamic> favs = data['favorites'];
          return favs.cast<Map<String, dynamic>>();
        }
      }
    } catch (e) {
      debugPrint('Firestore Fetch Error: $e');
    }
    return null;
  }

  @override
  void onClose() {
    unawaited(_authSubscription?.cancel());
    super.onClose();
  }

  Future<void> saveUserOnboarding(String age, String reason) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      await _db.collection('users').doc(uid).set({
        'onboarding': {'age': age, 'reason': reason},
        'onboarding_completed_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Firestore Onboarding Save Error: $e');
    }
  }

  Future<void> updateUserProfile({
    String? fcmToken,
    String? segment,
    String? event,
    String? timezone,
    Map<String, dynamic>? extraData,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      final Map<String, dynamic> data = {
        'last_active_at': FieldValue.serverTimestamp(),
      };
      if (fcmToken != null) data['fcm_token'] = fcmToken;
      if (segment != null) data['segment'] = segment;
      if (event != null) data['event'] = event;
      if (timezone != null) data['timezone'] = timezone;

      // Merge extra data if provided
      if (extraData != null) {
        data.addAll(extraData);
      }

      if (_auth.currentUser == null) {
        debugPrint('Skip profile update: No user signed in.');
        return;
      }

      await _db.collection('users').doc(uid).set(data, SetOptions(merge: true));
    } catch (e) {
      if (e.toString().contains('permission-denied')) {
        debugPrint(
          'Firestore Permission Denied: Check Security Rules for "users" collection.',
        );
      } else {
        debugPrint('Error updating user profile in Firestore: $e');
      }
    }
  }
}
