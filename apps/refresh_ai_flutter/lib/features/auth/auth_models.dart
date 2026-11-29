class AuthUserProfile {
  const AuthUserProfile({
    required this.id,
    required this.firebaseUid,
    required this.email,
    this.displayName,
    this.photoUrl,
    this.isAdmin = false,
  });

  final String id;
  final String firebaseUid;
  final String email;
  final String? displayName;
  final String? photoUrl;
  final bool isAdmin;

  factory AuthUserProfile.fromJson(Map<String, dynamic> json) => AuthUserProfile(
        id: (json['id'] as String?) ?? '',
        firebaseUid: (json['firebase_uid'] as String?) ?? '',
        email: (json['email'] as String?) ?? '',
        displayName: json['display_name'] as String?,
        photoUrl: json['photo_url'] as String?,
        isAdmin: (json['is_admin'] as bool?) ?? false,
      );
}

enum AuthStatus {
  initializing,
  unauthenticated,
  deviceBlocked,
  authenticated,
  firebaseNotConfigured,
}

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.firebaseEmail,
    this.firebaseDisplayName,
    this.registeredDeviceId,
    this.deviceBlockedCode,
    this.errorMessage,
    this.infoMessage,
    this.busy = false,
  });

  final AuthStatus status;
  final AuthUserProfile? user;
  final String? firebaseEmail;
  final String? firebaseDisplayName;
  final String? registeredDeviceId;
  final String? deviceBlockedCode;
  final String? errorMessage;
  final String? infoMessage;
  final bool busy;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;
  bool get hasFirebaseSession =>
      (status == AuthStatus.authenticated || status == AuthStatus.deviceBlocked) &&
      user != null;

  AuthState copyWith({
    AuthStatus? status,
    AuthUserProfile? user,
    String? firebaseEmail,
    String? firebaseDisplayName,
    String? registeredDeviceId,
    String? deviceBlockedCode,
    String? errorMessage,
    String? infoMessage,
    bool? busy,
    bool clearError = false,
    bool clearInfo = false,
    bool clearUser = false,
    bool clearDevice = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      firebaseEmail: firebaseEmail ?? this.firebaseEmail,
      firebaseDisplayName: firebaseDisplayName ?? this.firebaseDisplayName,
      registeredDeviceId:
          clearDevice ? null : (registeredDeviceId ?? this.registeredDeviceId),
      deviceBlockedCode:
          clearDevice ? null : (deviceBlockedCode ?? this.deviceBlockedCode),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
      busy: busy ?? this.busy,
    );
  }
}
