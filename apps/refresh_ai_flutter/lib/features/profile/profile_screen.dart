import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = RefreshAiPalette.of(context);
    final auth = ref.watch(authControllerProvider);
    final usage = ref.watch(usageControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final user = auth.user;
    final displayName =
        (user?.displayName != null && user!.displayName!.trim().isNotEmpty)
            ? user.displayName!
            : ((user?.email.trim().isNotEmpty ?? false)
                ? user!.email
                : 'REFRESH User');
    final avatarInitial = displayName.trim().characters.isNotEmpty
        ? displayName.trim().characters.first.toUpperCase()
        : 'R';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s16),
          children: <Widget>[
            Text(
              'Profile',
              style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: palette.accentTint,
                    child: Text(
                      avatarInitial,
                      style: AppTypography.screenTitle.copyWith(color: palette.accent),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          displayName,
                          style: AppTypography.sectionHeading.copyWith(
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.email ?? '',
                          style: AppTypography.label.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Memory: ${settings.preferences.memoryEnabled ? 'Enabled' : 'Disabled'} • Theme: ${settings.preferences.theme.title}',
                          style: AppTypography.caption.copyWith(
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              onTap: () => context.go('/devices'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.devices_rounded, color: palette.accent),
                title: const Text('Registered Devices'),
                subtitle: const Text('Manage active phone slots (20 global cap)'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            RefreshSurfaceCard(
              onTap: () => context.go('/usage'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.bar_chart_rounded, color: palette.accent),
                title: const Text('Usage & Token Telemetry'),
                subtitle: Text(
                  '${usage.summary.totalRequests} requests • ${usage.summary.totalTokens} tokens',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            RefreshSurfaceCard(
              onTap: () => context.go('/settings'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.tune_rounded, color: palette.silverMetallic),
                title: const Text('Account Settings & Controls'),
                subtitle: const Text(
                  'Theme, language, memory permissions, data export & security',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            RefreshSurfaceCard(
              onTap: () => context.go('/memory'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.psychology_outlined, color: palette.silverMetallic),
                title: const Text('Memory Vault'),
                subtitle: const Text('Inspect, edit, approve, or clear stored facts'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.s20),
            OutlinedButton.icon(
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}

