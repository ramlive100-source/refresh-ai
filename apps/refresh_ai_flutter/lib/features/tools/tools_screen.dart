import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/tools/tools_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ToolsScreen extends ConsumerStatefulWidget {
  const ToolsScreen({super.key});

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  final TextEditingController _calcCtrl = TextEditingController(text: 'sqrt(144) + 8 * 2');
  final TextEditingController _tzCtrl = TextEditingController(text: 'UTC');
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _calcCtrl.dispose();
    _tzCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runInteractiveTool(ToolDescriptorModel tool) async {
    final notifier = ref.read(toolsControllerProvider.notifier);
    Map<String, dynamic> args = <String, dynamic>{};

    if (tool.name == 'calculator') {
      args = <String, dynamic>{'expression': _calcCtrl.text.trim()};
    } else if (tool.name == 'datetime_utils') {
      args = <String, dynamic>{'timezone_name': _tzCtrl.text.trim()};
    } else if (tool.name == 'conversation_search') {
      args = <String, dynamic>{'query': _searchCtrl.text.trim(), 'limit': 5};
    } else if (tool.name == 'memory_retrieval') {
      args = <String, dynamic>{'query': _searchCtrl.text.trim(), 'limit': 10};
    }

    var confirmed = !tool.requiresConfirmation;
    if (tool.requiresConfirmation) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Confirm ${tool.name}'),
          content: Text(
            'This tool requires explicit confirmation before execution:\n\n${tool.description}',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm & Run'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      confirmed = true;
    }

    await notifier.runTool(name: tool.name, arguments: args, confirmed: confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final state = ref.watch(toolsControllerProvider);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: RefreshIndicator(
          onRefresh: () => ref.read(toolsControllerProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.s16),
            children: <Widget>[
              Text(
                'Controlled Tools & Audit Log',
                style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                'All tools enforce backend schema validation, user ownership, and confirmation policies.',
                style: AppTypography.label.copyWith(color: palette.textSecondary),
              ),
              const SizedBox(height: AppSpacing.s16),
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                  child: RefreshSurfaceCard(
                    borderColor: palette.danger.withValues(alpha: 0.5),
                    child: Text(
                      state.errorMessage!,
                      style: AppTypography.label.copyWith(color: palette.danger),
                    ),
                  ),
                ),
              if (state.lastResult != null) ...<Widget>[
                RefreshSurfaceCard(
                  borderColor: palette.accent.withValues(alpha: 0.45),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Last Execution: ${state.lastResult!.toolName} (${state.lastResult!.status})',
                        style: AppTypography.sectionHeading.copyWith(
                          fontSize: 14,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      SelectableText(
                        const JsonEncoder.withIndent('  ').convert(
                          state.lastResult!.result ?? <String, dynamic>{'error': state.lastResult!.error},
                        ),
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s16),
              ],
              for (final tool in state.tools) ...<Widget>[
                RefreshSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              tool.name,
                              style: AppTypography.sectionHeading.copyWith(
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: tool.enabled
                                  ? palette.success.withValues(alpha: 0.14)
                                  : palette.surfaceSecondary,
                              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                            ),
                            child: Text(
                              tool.enabled ? 'ENABLED' : 'DISABLED',
                              style: AppTypography.caption.copyWith(
                                color: tool.enabled ? palette.success : palette.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s4),
                      Text(
                        tool.description,
                        style: AppTypography.label.copyWith(color: palette.textSecondary),
                      ),
                      const SizedBox(height: AppSpacing.s12),
                      if (tool.name == 'calculator')
                        TextField(
                          controller: _calcCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Math Expression',
                          ),
                        )
                      else if (tool.name == 'datetime_utils')
                        TextField(
                          controller: _tzCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Timezone (e.g. UTC, Asia/Kolkata)',
                          ),
                        )
                      else if (tool.name == 'conversation_search' ||
                          tool.name == 'memory_retrieval')
                        TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            labelText: tool.name == 'conversation_search'
                                ? 'Search query'
                                : 'Optional keyword filter',
                          ),
                        ),
                      const SizedBox(height: AppSpacing.s12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              tool.requiresConfirmation
                                  ? 'Policy: Confirmation Required'
                                  : 'Policy: Read-Only',
                              style: AppTypography.caption.copyWith(color: palette.textMuted),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s8),
                          FilledButton(
                            onPressed: (!tool.enabled || state.executing)
                                ? null
                                : () => _runInteractiveTool(tool),
                            child: Text(tool.enabled ? 'Execute' : 'Unavailable'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
              ],
              const SizedBox(height: AppSpacing.s8),
              Text(
                'Recent Audit Trail',
                style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s8),
              if (state.audits.isEmpty)
                Text(
                  'No tool executions recorded yet.',
                  style: AppTypography.label.copyWith(color: palette.textSecondary),
                )
              else
                for (final audit in state.audits.take(10))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: RefreshSurfaceCard(
                      padding: const EdgeInsets.all(AppSpacing.s12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                audit.toolName,
                                style: AppTypography.sectionHeading.copyWith(
                                  fontSize: 13.5,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                audit.status.toUpperCase(),
                                style: AppTypography.caption.copyWith(
                                  color: audit.status == 'completed'
                                      ? palette.success
                                      : palette.warning,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            audit.inputSummary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(color: palette.textSecondary),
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
