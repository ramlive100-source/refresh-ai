import 'package:flutter/foundation.dart';

abstract final class AppConfig {
  static const String appName = 'REFRESH AI';
  static const String tagline = 'YOUR AI. YOUR MEMORY. YOUR SYSTEM.';

  /// Compile-time override: `--dart-define=REFRESH_AI_API_URL=https://refresh-ai.onrender.com`
  static const String compileTimeApiUrl = String.fromEnvironment('REFRESH_AI_API_URL');

  /// Debug-only Android Wi-Fi development backend URL. Never used in release builds.
  static const String defaultAndroidDevApiUrl = 'http://192.168.1.2:8000';

  /// Only debug/profile builds permit editing custom backend endpoints or LAN URLs.
  static bool get allowCustomEndpointEditing => !kReleaseMode;

  /// Optional Firebase Web / Android client configuration passed via `--dart-define`
  /// when not using generated `firebase_options.dart`.
  static const String firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseMessagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const String firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const String firebaseAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const bool useFirebaseEmulator = bool.fromEnvironment('USE_FIREBASE_EMULATOR');
  static const String firebaseEmulatorHost = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '127.0.0.1',
  );
  static const int firebaseEmulatorPort = int.fromEnvironment(
    'FIREBASE_EMULATOR_PORT',
    defaultValue: 9099,
  );

  static String get defaultBackendBaseUrl {
    final trimmedCompile = compileTimeApiUrl.trim();
    if (trimmedCompile.isNotEmpty) {
      final normalized = _normalizeBaseUrl(trimmedCompile);
      if (!kReleaseMode || validateBackendUrl(normalized, releaseMode: true) == null) {
        return normalized;
      }
      return '';
    }
    if (kReleaseMode) {
      // Production release builds MUST specify `--dart-define=REFRESH_AI_API_URL=https://...`
      return '';
    }
    if (kIsWeb) {
      return 'http://127.0.0.1:8000';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return defaultAndroidDevApiUrl;
    }
    return 'http://127.0.0.1:8000';
  }

  static bool get hasCompileTimeFirebaseOptions =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseMessagingSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool _isLocalOrPrivateHost(String host) {
    final normalized = host.toLowerCase();
    if (normalized == 'localhost' ||
        normalized == '127.0.0.1' ||
        normalized == '10.0.2.2' ||
        normalized == '::1' ||
        normalized.endsWith('.local')) {
      return true;
    }
    final parts = normalized.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return false;
      octets.add(value);
    }
    final a = octets[0];
    final b = octets[1];
    if (a == 127 || a == 10 || a == 0) return true;
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 169 && b == 254) return true;
    return false;
  }

  static String? validateBackendUrl(String raw, {bool releaseMode = kReleaseMode}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return releaseMode
          ? 'Production API URL is missing. Build with --dart-define=REFRESH_AI_API_URL=https://...'
          : 'Enter the REFRESH AI backend URL.';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return releaseMode
          ? 'Enter a valid public https:// URL.'
          : 'Enter a valid URL such as https://refresh-ai.onrender.com or http://192.168.1.2:8000.';
    }
    if (releaseMode) {
      if (uri.scheme != 'https') {
        return 'Production builds require https://.';
      }
      if (_isLocalOrPrivateHost(uri.host)) {
        return 'Production builds cannot use localhost or private LAN IP addresses.';
      }
      return null;
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      return 'URL must start with https:// or http:// (local/LAN dev only).';
    }
    if (uri.scheme == 'http' && !_isLocalOrPrivateHost(uri.host)) {
      return 'Remote backends must use https://.';
    }
    return null;
  }
}
