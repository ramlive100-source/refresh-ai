import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class UsageScreen extends ConsumerWidget {
  const UsageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = RefreshAiPalette.of(context);
    final state = ref.watch(usageControllerProvider);
    final summary = state.summary;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: RefreshIndicator(
          onRefresh: () => ref.read(usageControllerProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            children: <Widget>[
              Text(
                'Usage & Telemetry',
                style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                'Server-recorded token usage, estimated API cost, and latency metrics.',
                style: AppTypography.label.copyWith(color: palette.textSecondary),
              ),
              const SizedBox(height: AppSpacing.s16),
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                  child: Text(
                    state.errorMessage!,
                    style: AppTypography.label.copyWith(color: palette.danger),
                  ),
                ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 600;
                  final tileWidth = wide
                      ? (constraints.maxWidth - AppSpacing.s12 * 3) / 4
                      : (constraints.maxWidth - AppSpacing.s12) / 2;
                  return Wrap(
                    spacing: AppSpacing.s12,
                    runSpacing: AppSpacing.s12,
                    children: <Widget>[
                      _MetricTile(
                        width: tileWidth,
                        label: 'Requests',
                        value: '${summary.totalRequests}',
                      ),
                      _MetricTile(
                        width: tileWidth,
                        label: 'Total Tokens',
                        value: '${summary.totalTokens}',
                      ),
                      _MetricTile(
                        width: tileWidth,
                        label: 'Est. Cost (USD)',
                        value: '\$${summary.estimatedCostUsd.toStringAsFixed(4)}',
                      ),
                      _MetricTile(
                        width: tileWidth,
                        label: 'Avg Latency',
                        value: summary.averageLatencyMs != null
                            ? '${summary.averageLatencyMs!.round()} ms'
                            : '—',
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.s20),
              Text(
                'By Model',
                style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s8),
              if (summary.byModel.isEmpty)
                RefreshSurfaceCard(
                  child: Text(
                    'No AI requests recorded yet.',
                    style: AppTypography.body.copyWith(color: palette.textSecondary),
                  ),
                )
              else
                for (final item in summary.byModel)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: RefreshSurfaceCard(
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${item.provider} • ${item.model}',
                                  style: AppTypography.sectionHeading.copyWith(
                                    fontSize: 14,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${item.requests} requests • ${item.inputTokens} in / ${item.outputTokens} out',
                                  style: AppTypography.label.copyWith(
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '\$${item.estimatedCostUsd.toStringAsFixed(4)}',
                            style: AppTypography.sectionHeading.copyWith(
                              color: palette.silverBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: AppSpacing.s20),
              Text(
                'Recent Requests',
                style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s8),
              for (final rec in summary.recentRecords)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: RefreshSurfaceCard(
                    padding: const EdgeInsets.all(AppSpacing.s12),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                rec.model,
                                style: AppTypography.label.copyWith(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${rec.inputTokens} in • ${rec.outputTokens} out'
                                '${rec.latencyMs != null ? ' • ${rec.latencyMs} ms' : ''}',
                                style: AppTypography.caption.copyWith(
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '\$${rec.estimatedCost.toStringAsFixed(5)}',
                          style: AppTypography.caption.copyWith(color: palette.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.width,
    required this.label,
    required this.value,
  });

  final double width;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    return SizedBox(
      width: width,
      child: RefreshSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: AppTypography.caption.copyWith(color: palette.textSecondary),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              value,
              style: AppTypography.metricValue.copyWith(color: palette.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

