import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';

class AuthIdentitySnapshot {
  const AuthIdentitySnapshot({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? photoUrl;
}

abstract class AuthRepository {
  bool get isFirebaseReady;
  Stream<AuthIdentitySnapshot?> authStateChanges();
  AuthIdentitySnapshot? get currentIdentity;
  Future<String?> getIdToken({bool forceRefresh = false});
  Future<void> signInWithEmailPassword({required String email, required String password});
  Future<void> signUpWithEmailPassword({
    required String email,
    required String password,
    String? displayName,
  });
  Future<void> sendPasswordResetEmail(String email);
  Future<void> signOut();
  Future<void> deleteFirebaseUser();
  Future<AuthUserProfile> syncWithBackend(ApiClient apiClient, {String? displayName});
  Future<Map<String, dynamic>> exportUserData(ApiClient apiClient);
  Future<void> deleteAccountOnBackend(ApiClient apiClient);
}

class FirebaseAuthRepository implements AuthRepository {
  @override
  bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  AuthIdentitySnapshot? _mapUser(User? user) {
    if (user == null) return null;
    return AuthIdentitySnapshot(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }

  @override
  Stream<AuthIdentitySnapshot?> authStateChanges() {
    if (!isFirebaseReady) {
      return Stream<AuthIdentitySnapshot?>.value(null);
    }
    return _auth.idTokenChanges().map(_mapUser);
  }

  @override
  AuthIdentitySnapshot? get currentIdentity {
    if (!isFirebaseReady) return null;
    return _mapUser(_auth.currentUser);
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    if (!isFirebaseReady) return null;
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await user.getIdToken(forceRefresh);
    } on FirebaseAuthException catch (err) {
      if (err.code == 'user-token-expired' ||
          err.code == 'user-disabled' ||
          err.code == 'invalid-user-token' ||
          err.code == 'user-not-found') {
        await _auth.signOut();
      }
      return null;
    }
  }

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    if (!isFirebaseReady) {
      throw StateError('Firebase client configuration is missing.');
    }
    await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
  }

  @override
  Future<void> signUpWithEmailPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (!isFirebaseReady) {
      throw StateError('Firebase client configuration is missing.');
    }
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    if (displayName != null && displayName.trim().isNotEmpty) {
      await cred.user?.updateDisplayName(displayName.trim());
      await cred.user?.reload();
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (!isFirebaseReady) {
      throw StateError('Firebase client configuration is missing.');
    }
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  @override
  Future<void> signOut() async {
    if (!isFirebaseReady) return;
    await _auth.signOut();
  }

  @override
  Future<void> deleteFirebaseUser() async {
    if (!isFirebaseReady) return;
    await _auth.currentUser?.delete();
  }

  @override
  Future<AuthUserProfile> syncWithBackend(ApiClient apiClient, {String? displayName}) async {
    final payload = <String, dynamic>{
      if (displayName != null && displayName.trim().isNotEmpty)
        'display_name': displayName.trim(),
    };
    final decoded = await apiClient.postJson('/api/v1/auth/sync', body: payload);
    return AuthUserProfile.fromJson(decoded as Map<String, dynamic>);
  }

  @override
  Future<Map<String, dynamic>> exportUserData(ApiClient apiClient) async {
    final decoded = await apiClient.getJson('/api/v1/auth/export');
    return decoded as Map<String, dynamic>;
  }

  @override
  Future<void> deleteAccountOnBackend(ApiClient apiClient) async {
    await apiClient.deleteJson('/api/v1/auth/me');
  }
}

