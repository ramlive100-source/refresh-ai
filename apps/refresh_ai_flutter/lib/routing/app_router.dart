import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/responsive_scaffold.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/auth/auth_screen.dart';
import 'package:refresh_ai_flutter/features/chat/chat_screen.dart';
import 'package:refresh_ai_flutter/features/conversations/history_screen.dart';
import 'package:refresh_ai_flutter/features/devices/devices_screen.dart';
import 'package:refresh_ai_flutter/features/memory/memory_screen.dart';
import 'package:refresh_ai_flutter/features/profile/profile_screen.dart';
import 'package:refresh_ai_flutter/features/settings/settings_screen.dart';
import 'package:refresh_ai_flutter/features/tools/tools_screen.dart';
import 'package:refresh_ai_flutter/features/usage/usage_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/chat',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final onAuthRoute = state.matchedLocation == '/auth';
      final onBlockedRoute = state.matchedLocation == '/device-blocked';

      if (authState.status == AuthStatus.initializing) {
        return null;
      }
      if (authState.status == AuthStatus.deviceBlocked) {
        return onBlockedRoute ? null : '/device-blocked';
      }
      if (!authState.isAuthenticated) {
        return onAuthRoute ? null : '/auth';
      }
      if (onAuthRoute || onBlockedRoute) {
        return '/chat';
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/device-blocked',
        builder: (context, state) => const DevicesScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => ResponsiveShellScaffold(
          location: state.uri.path,
          child: child,
        ),
        routes: <RouteBase>[
          GoRoute(
            path: '/chat',
            builder: (context, state) => const ChatScreen(),
            routes: <RouteBase>[
              GoRoute(
                path: ':conversationId',
                builder: (context, state) => ChatScreen(
                  conversationId: state.pathParameters['conversationId'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/history',
            builder: (context, state) => const HistoryScreen(),
          ),
          GoRoute(
            path: '/memory',
            builder: (context, state) => const MemoryScreen(),
          ),
          GoRoute(
            path: '/tools',
            builder: (context, state) => const ToolsScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/devices',
            builder: (context, state) => const DevicesScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/usage',
            builder: (context, state) => const UsageScreen(),
          ),
        ],
      ),
    ],
  );
});
