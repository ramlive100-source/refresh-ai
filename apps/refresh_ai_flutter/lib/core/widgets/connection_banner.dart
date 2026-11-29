import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class BackendHealthStatus {
  const BackendHealthStatus({
    required this.reachable,
    required this.providerConfigured,
    required this.databaseStatus,
    this.errorMessage,
  });

  final bool reachable;
  final bool providerConfigured;
  final String databaseStatus;
  final String? errorMessage;

  static const BackendHealthStatus checking = BackendHealthStatus(
    reachable: true,
    providerConfigured: true,
    databaseStatus: 'checking',
  );
}

class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({
    super.key,
    required this.status,
    required this.onRetry,
    this.onConfigureEndpoint,
  });

  final BackendHealthStatus status;
  final VoidCallback onRetry;
  final VoidCallback? onConfigureEndpoint;

  @override
  Widget build(BuildContext context) {
    if (status.reachable && status.providerConfigured && status.databaseStatus != 'error') {
      return const SizedBox.shrink();
    }
    final palette = RefreshAiPalette.of(context);
    final isDisconnected = !status.reachable;
    final bannerColor = isDisconnected ? palette.danger : palette.warning;
    final message = isDisconnected
        ? (status.errorMessage ?? 'Unable to reach REFRESH AI server. If waking from sleep, wait 30–60s and tap Retry.')
        : (!status.providerConfigured
            ? 'Server connected, but AI provider is not configured on the backend.'
            : 'Database readiness degraded (${status.databaseStatus}).');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: 10),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.14),
        border: Border(
          bottom: BorderSide(color: bannerColor.withValues(alpha: 0.45)),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isDisconnected ? Icons.cloud_off_rounded : Icons.warning_amber_rounded,
            size: 18,
            color: bannerColor,
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.label.copyWith(color: palette.textPrimary),
            ),
          ),
          if (onConfigureEndpoint != null)
            TextButton(
              onPressed: onConfigureEndpoint,
              child: const Text('Server URL'),
            ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

