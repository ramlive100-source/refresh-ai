import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/auth/auth_repository.dart';

class AuthController extends Notifier<AuthState> {
  StreamSubscription<AuthIdentitySnapshot?>? _sub;
  bool _manualAuthBusy = false;
  Future<void>? _inFlightSync;

  @override
  AuthState build() {
    final repo = ref.watch(authRepositoryProvider);
    _sub?.cancel();

    if (!repo.isFirebaseReady) {
      return const AuthState(
        status: AuthStatus.firebaseNotConfigured,
        errorMessage:
            'Firebase is not configured for this build yet. Add google-services.json (Android) or pass --dart-define Firebase options (Web).',
      );
    }

    _sub = repo.authStateChanges().listen((identity) {
      if (_manualAuthBusy) return;
      if (identity == null) {
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          clearUser: true,
          busy: false,
        );
      } else {
        unawaited(_syncSession(identity));
      }
    });

    ref.onDispose(() {
      _sub?.cancel();
    });

    final current = repo.currentIdentity;
    if (current != null) {
      Future.microtask(() => _syncSession(current));
      return AuthState(
        status: AuthStatus.initializing,
        firebaseEmail: current.email,
        firebaseDisplayName: current.displayName,
        busy: true,
      );
    }

    return const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> _syncSession(AuthIdentitySnapshot identity) async {
    if (_inFlightSync != null) {
      await _inFlightSync;
      return;
    }
    final completer = Completer<void>();
    _inFlightSync = completer.future;
    state = state.copyWith(
      busy: true,
      firebaseEmail: identity.email,
      firebaseDisplayName: identity.displayName,
      clearError: true,
    );
    try {
      final repo = ref.read(authRepositoryProvider);
      final api = ref.read(apiClientProvider);
      final deviceRepo = ref.read(deviceRepositoryProvider);
      final deviceStore = ref.read(deviceIdStoreProvider);

      final profile = await repo.syncWithBackend(
        api,
        displayName: identity.displayName,
      );

      final installId = await deviceStore.getOrCreateInstallId();
      try {
        final enrolled = await deviceRepo.enrollDevice(
          installationId: installId,
          displayName: kIsWeb ? 'Web Browser' : 'Android Phone',
          platform: kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
        );
        await deviceStore.setRegisteredDeviceId(enrolled.device.id);
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: profile,
          registeredDeviceId: enrolled.device.id,
          busy: false,
          clearError: true,
        );
      } on ApiException catch (devErr) {
        if (devErr.isDeviceLimitReached || devErr.isDeviceRevoked) {
          await deviceStore.setRegisteredDeviceId(null);
          state = state.copyWith(
            status: AuthStatus.deviceBlocked,
            user: profile,
            deviceBlockedCode: devErr.code,
            busy: false,
            errorMessage: devErr.message,
          );
        } else {
          rethrow;
        }
      }
    } on ApiException catch (err) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        clearDevice: true,
        busy: false,
        errorMessage: err.message,
      );
    } catch (err) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        clearUser: true,
        clearDevice: true,
        busy: false,
        errorMessage: 'Authentication sync failed: $err',
      );
    } finally {
      _inFlightSync = null;
      if (!completer.isCompleted) completer.complete();
    }
  }

  Future<void> retryBackendSync() async {
    final repo = ref.read(authRepositoryProvider);
    final current = repo.currentIdentity;
    if (current == null) return;
    await _syncSession(current);
  }

  Future<bool> signIn({required String email, required String password}) async {
    final repo = ref.read(authRepositoryProvider);
    _manualAuthBusy = true;
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await repo.signInWithEmailPassword(email: email, password: password);
      final current = repo.currentIdentity;
      if (current != null) {
        await _syncSession(current);
      }
      return state.isAuthenticated;
    } on FirebaseAuthException catch (err) {
      state = state.copyWith(busy: false, errorMessage: _friendlyFirebaseError(err));
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    } finally {
      _manualAuthBusy = false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    _manualAuthBusy = true;
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await repo.signUpWithEmailPassword(
        email: email,
        password: password,
        displayName: displayName,
      );
      final current = repo.currentIdentity;
      if (current != null) {
        await _syncSession(current);
      }
      return state.isAuthenticated;
    } on FirebaseAuthException catch (err) {
      state = state.copyWith(busy: false, errorMessage: _friendlyFirebaseError(err));
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    } finally {
      _manualAuthBusy = false;
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    final repo = ref.read(authRepositoryProvider);
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await repo.sendPasswordResetEmail(email);
      state = state.copyWith(
        busy: false,
        infoMessage: 'Password reset link sent to ${email.trim()}. Check your inbox.',
      );
      return true;
    } on FirebaseAuthException catch (err) {
      state = state.copyWith(busy: false, errorMessage: _friendlyFirebaseError(err));
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    }
  }

  Future<void> signOut() async {
    final repo = ref.read(authRepositoryProvider);
    await ref.read(deviceIdStoreProvider).setRegisteredDeviceId(null);
    await repo.signOut();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  void handleSessionExpired(String reason) {
    unawaited(ref.read(deviceIdStoreProvider).setRegisteredDeviceId(null));
    state = AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: reason,
    );
  }

  void handleDeviceBlocked(String code, String message) {
    unawaited(ref.read(deviceIdStoreProvider).setRegisteredDeviceId(null));
    state = state.copyWith(
      status: AuthStatus.deviceBlocked,
      deviceBlockedCode: code,
      errorMessage: message,
      busy: false,
    );
  }

  Future<Map<String, dynamic>?> exportAccountData() async {
    final repo = ref.read(authRepositoryProvider);
    final api = ref.read(apiClientProvider);
    try {
      return await repo.exportUserData(api);
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
      return null;
    }
  }

  Future<bool> deleteAccount() async {
    final repo = ref.read(authRepositoryProvider);
    final api = ref.read(apiClientProvider);
    state = state.copyWith(busy: true, clearError: true);
    try {
      await repo.deleteAccountOnBackend(api);
      try {
        await repo.deleteFirebaseUser();
      } catch (_) {
        await repo.signOut();
      }
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        infoMessage: 'Account and all backend data permanently deleted.',
      );
      return true;
    } on ApiException catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.message);
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    }
  }

  void updateLocalUserProfile(AuthUserProfile updated) {
    state = state.copyWith(user: updated);
  }

  static String _friendlyFirebaseError(FirebaseAuthException err) {
    switch (err.code) {
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'Choose a stronger password (at least 6 characters).';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment before trying again.';
      case 'requires-recent-login':
        return 'Please sign in again before deleting your account.';
      default:
        return err.message ?? 'Authentication failed (${err.code}).';
    }
  }
}

