import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/devices/device_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  Future<void> _confirmOwnRevoke(
    BuildContext context,
    WidgetRef ref,
    RegisteredDeviceModel dev,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke Registered Device'),
        content: Text(
          dev.isCurrent
              ? 'Revoking this device will immediately end access on this phone and free 1 slot.'
              : 'Revoke "${dev.displayName ?? dev.platform}" and free its slot?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(devicesControllerProvider.notifier).revokeOwnDevice(dev);
    }
  }

  Future<void> _confirmAdminRevoke(
    BuildContext context,
    WidgetRef ref,
    AdminDeviceModel dev, {
    required bool block,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(block ? 'Block & Revoke Device' : 'Admin Revoke Device'),
        content: Text(
          '${block ? 'Permanently block' : 'Revoke'} device "${dev.displayName ?? dev.platform}" belonging to ${dev.userEmail ?? dev.firebaseUid} and free slot ${dev.slotNumber ?? '-'}?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(block ? 'Block Device' : 'Revoke Device'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(devicesControllerProvider.notifier)
          .adminRevokeDevice(dev, block: block);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = RefreshAiPalette.of(context);
    final auth = ref.watch(authControllerProvider);
    final devicesState = ref.watch(devicesControllerProvider);
    final cap = devicesState.capacity;
    final isBlocked = auth.status == AuthStatus.deviceBlocked;
    final isAdmin = auth.user?.isAdmin ?? false;

    final bodyContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Registered Devices',
                    style: AppTypography.screenTitle
                        .copyWith(color: palette.textPrimary),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh Devices',
                  onPressed: devicesState.loading
                      ? null
                      : () => ref
                          .read(devicesControllerProvider.notifier)
                          .refreshAll(),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            if (isBlocked) ...<Widget>[
              RefreshSurfaceCard(
                borderColor: palette.danger.withValues(alpha: 0.6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      auth.deviceBlockedCode == 'DEVICE_LIMIT_REACHED'
                          ? 'Device Limit Reached (20/20)'
                          : 'Device Access Restricted',
                      style: AppTypography.sectionHeading
                          .copyWith(color: palette.danger),
                    ),
                    const SizedBox(height: AppSpacing.s8),
                    Text(
                      auth.errorMessage ??
                          'Enroll this device or revoke an older device to free a slot.',
                      style: AppTypography.body
                          .copyWith(color: palette.textPrimary),
                    ),
                    const SizedBox(height: AppSpacing.s12),
                    Wrap(
                      spacing: AppSpacing.s8,
                      runSpacing: AppSpacing.s8,
                      children: <Widget>[
                        FilledButton.icon(
                          onPressed: auth.busy
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .retryBackendSync(),
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text('Retry Enrollment'),
                        ),
                        OutlinedButton(
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .signOut(),
                          child: const Text('Sign Out'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
            ],
            if (devicesState.errorMessage != null) ...<Widget>[
              RefreshSurfaceCard(
                borderColor: palette.danger.withValues(alpha: 0.5),
                child: Text(
                  devicesState.errorMessage!,
                  style: AppTypography.label.copyWith(color: palette.danger),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
            ],
            if (devicesState.infoMessage != null) ...<Widget>[
              RefreshSurfaceCard(
                borderColor: palette.success.withValues(alpha: 0.5),
                child: Text(
                  devicesState.infoMessage!,
                  style: AppTypography.label.copyWith(color: palette.success),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
            ],
            if (cap != null)
              RefreshSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Platform Capacity: ${cap.activeDevices} / ${cap.maxDevices} active devices',
                      style: AppTypography.sectionHeading
                          .copyWith(color: palette.textPrimary),
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      '${cap.availableSlots} slot(s) currently available across REFRESH AI.',
                      style: AppTypography.label
                          .copyWith(color: palette.textSecondary),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              'Your Devices',
              style: AppTypography.sectionHeading
                  .copyWith(color: palette.textPrimary),
            ),
            const SizedBox(height: AppSpacing.s8),
            if (devicesState.loading && devicesState.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.s24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (devicesState.items.isEmpty)
              RefreshSurfaceCard(
                child: Text(
                  'No registered devices for this account yet.',
                  style:
                      AppTypography.label.copyWith(color: palette.textSecondary),
                ),
              )
            else
              for (final dev in devicesState.items) ...<Widget>[
                RefreshSurfaceCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      dev.isActive
                          ? Icons.smartphone_rounded
                          : Icons.phonelink_erase_rounded,
                      color: dev.isActive ? palette.accent : palette.textMuted,
                    ),
                    title: Text(
                      '${dev.displayName ?? dev.platform}'
                      '${dev.isCurrent ? ' (This Device)' : ''}',
                    ),
                    subtitle: Text(
                      'Status: ${dev.status.toUpperCase()}'
                      '${dev.slotNumber != null ? ' • Slot ${dev.slotNumber}/20' : ''}'
                      '\nPlatform: ${dev.platform}',
                    ),
                    trailing: dev.isActive
                        ? TextButton(
                            onPressed: devicesState.busy
                                ? null
                                : () => _confirmOwnRevoke(context, ref, dev),
                            child: Text(
                              'Revoke',
                              style: TextStyle(color: palette.danger),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
            if (isAdmin) ...<Widget>[
              const SizedBox(height: AppSpacing.s20),
              Text(
                'Admin Global Devices (${devicesState.adminItems.length})',
                style: AppTypography.sectionHeading
                    .copyWith(color: palette.accent),
              ),
              const SizedBox(height: AppSpacing.s8),
              for (final adm in devicesState.adminItems) ...<Widget>[
                RefreshSurfaceCard(
                  borderColor: adm.isActive
                      ? palette.borderHairline
                      : palette.textMuted.withValues(alpha: 0.25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${adm.displayName ?? adm.platform} • ${adm.userEmail ?? adm.firebaseUid}',
                              style: AppTypography.label.copyWith(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            adm.isActive
                                ? 'Slot ${adm.slotNumber ?? '-'}'
                                : adm.status.toUpperCase(),
                            style: AppTypography.caption.copyWith(
                              color: adm.isActive
                                  ? palette.success
                                  : palette.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'UID: ${adm.firebaseUid} • Platform: ${adm.platform}',
                        style: AppTypography.caption
                            .copyWith(color: palette.textMuted),
                      ),
                      if (adm.isActive) ...<Widget>[
                        const SizedBox(height: AppSpacing.s8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            TextButton(
                              onPressed: devicesState.busy
                                  ? null
                                  : () => _confirmAdminRevoke(context, ref, adm,
                                      block: false),
                              child: const Text('Revoke Slot'),
                            ),
                            TextButton(
                              onPressed: devicesState.busy
                                  ? null
                                  : () => _confirmAdminRevoke(context, ref, adm,
                                      block: true),
                              child: Text(
                                'Block',
                                style: TextStyle(color: palette.danger),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
              if (devicesState.auditLogs.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.s16),
                Text(
                  'Recent Device Audit Events',
                  style: AppTypography.sectionHeading
                      .copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: AppSpacing.s8),
                RefreshSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final log in devicesState.auditLogs.take(15))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '${log.action} • actor=${log.actorFirebaseUid}'
                            '${log.targetFirebaseUid != null ? ' -> ${log.targetFirebaseUid}' : ''}',
                            style: AppTypography.caption
                                .copyWith(color: palette.textSecondary),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );

    if (isBlocked) {
      return Scaffold(
        body: SafeArea(child: bodyContent),
      );
    }
    return bodyContent;
  }
}

