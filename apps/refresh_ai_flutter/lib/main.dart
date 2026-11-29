import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/refresh_ai_app.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';

Future<void> _configureAuthEmulatorIfEnabled() async {
  if (!AppConfig.useFirebaseEmulator || Firebase.apps.isEmpty) return;
  final host = (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          AppConfig.firebaseEmulatorHost == '127.0.0.1')
      ? '10.0.2.2'
      : AppConfig.firebaseEmulatorHost;
  await FirebaseAuth.instance.useAuthEmulator(
    host,
    AppConfig.firebaseEmulatorPort,
  );
}

Future<void> _initFirebaseSafely() async {
  try {
    if (Firebase.apps.isEmpty) {
      if (AppConfig.hasCompileTimeFirebaseOptions) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: AppConfig.firebaseApiKey,
            appId: AppConfig.firebaseAppId,
            messagingSenderId: AppConfig.firebaseMessagingSenderId,
            projectId: AppConfig.firebaseProjectId,
            authDomain: AppConfig.firebaseAuthDomain.isEmpty
                ? null
                : AppConfig.firebaseAuthDomain,
          ),
        );
      } else if (!kIsWeb) {
        // On Android, reads google-services.json when configured.
        await Firebase.initializeApp();
      }
    }
    await _configureAuthEmulatorIfEnabled();
  } catch (_) {
    // Missing Firebase client config is surfaced cleanly in AuthScreen.
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }
  await _initFirebaseSafely();
  runApp(const ProviderScope(child: RefreshAiApp()));
}
