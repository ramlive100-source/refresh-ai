import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/routing/app_router.dart';
import 'package:refresh_ai_flutter/theme/app_theme.dart';

class RefreshAiApp extends ConsumerWidget {
  const RefreshAiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = settings.preferences.theme;

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(themeMode),
      routerConfig: router,
    );
  }
}

