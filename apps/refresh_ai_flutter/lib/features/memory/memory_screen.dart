import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/memory/memory_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key});

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor({MemoryItemModel? existing}) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MemoryEditorDialog(existing: existing),
    );
  }

  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Memories?'),
        content: const Text(
          'This permanently deletes every stored and suggested memory from your account.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(memoryControllerProvider.notifier).clearAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final state = ref.watch(memoryControllerProvider);
    final notifier = ref.read(memoryControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider);
    final memoryEnabled = settings.preferences.memoryEnabled;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.s12,
                runSpacing: AppSpacing.s8,
                children: <Widget>[
                  Text(
                    'Long-Term Memory',
                    style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
                  ),
                  Wrap(
                    spacing: AppSpacing.s8,
                    children: <Widget>[
                      if (state.items.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: _confirmClearAll,
                          icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                          label: const Text('Clear All'),
                        ),
                      FilledButton.icon(
                        onPressed: () => _openEditor(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add Memory'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
              RefreshSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s12,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Memory Context Injection',
                            style: AppTypography.sectionHeading.copyWith(
                              fontSize: 14,
                              color: palette.textPrimary,
                            ),
                          ),
                          Text(
                            memoryEnabled
                                ? 'Only user-approved memories are retrieved into chats. Passwords & financial secrets are blocked.'
                                : 'Memory is disabled. No stored memories are shared with AI prompts.',
                            style: AppTypography.label.copyWith(color: palette.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: memoryEnabled,
                      onChanged: (val) => ref
                          .read(settingsControllerProvider.notifier)
                          .updateSettings(memoryEnabled: val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              TextField(
                controller: _searchCtrl,
                onChanged: notifier.setSearch,
                decoration: const InputDecoration(
                  hintText: 'Search memories…',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('All'),
                      selected: state.selectedCategory == null,
                      onSelected: (_) => notifier.setCategoryFilter(null),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    for (final cat in MemoryCategoryType.values) ...<Widget>[
                      ChoiceChip(
                        label: Text(cat.label),
                        selected: state.selectedCategory == cat.wireName,
                        onSelected: (_) => notifier.setCategoryFilter(cat.wireName),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s12),
                  child: RefreshSurfaceCard(
                    borderColor: palette.danger.withValues(alpha: 0.5),
                    padding: const EdgeInsets.all(AppSpacing.s12),
                    child: Text(
                      state.errorMessage!,
                      style: AppTypography.label.copyWith(color: palette.danger),
                    ),
                  ),
                ),
              Expanded(
                child: state.loading && state.items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : state.items.isEmpty
                        ? Center(
                            child: Text(
                              'No memories stored yet. Add facts or approve suggestions from chat.',
                              textAlign: TextAlign.center,
                              style: AppTypography.body.copyWith(color: palette.textSecondary),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: notifier.refresh,
                            child: ListView.separated(
                              itemCount: state.items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.s8),
                              itemBuilder: (context, idx) {
                                final mem = state.items[idx];
                                return RefreshSurfaceCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: <Widget>[
                                          Expanded(
                                            child: Wrap(
                                              spacing: AppSpacing.s8,
                                              runSpacing: AppSpacing.s4,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: <Widget>[
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: palette.accentTint,
                                                    borderRadius: BorderRadius.circular(
                                                      AppSpacing.radiusPill,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    mem.categoryType.label,
                                                    style: AppTypography.caption.copyWith(
                                                      color: palette.accent,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  mem.userApproved
                                                      ? 'Approved'
                                                      : 'Pending Approval',
                                                  style: AppTypography.caption.copyWith(
                                                    color: mem.userApproved
                                                        ? palette.success
                                                        : palette.warning,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (!mem.userApproved)
                                            TextButton(
                                              onPressed: () =>
                                                  notifier.approveCandidate(mem.id),
                                              child: const Text('Approve'),
                                            ),
                                          IconButton(
                                            tooltip: 'Edit memory',
                                            icon: const Icon(Icons.edit_outlined, size: 18),
                                            onPressed: () => _openEditor(existing: mem),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete memory',
                                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                            onPressed: () => notifier.deleteMemory(mem.id),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.s8),
                                      Text(
                                        mem.content,
                                        style: AppTypography.body.copyWith(
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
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

class _MemoryEditorDialog extends ConsumerStatefulWidget {
  const _MemoryEditorDialog({this.existing});

  final MemoryItemModel? existing;

  @override
  ConsumerState<_MemoryEditorDialog> createState() =>
      _MemoryEditorDialogState();
}

class _MemoryEditorDialogState extends ConsumerState<_MemoryEditorDialog> {
  late final TextEditingController _contentCtrl =
      TextEditingController(text: widget.existing?.content ?? '');
  late MemoryCategoryType _selectedCat =
      widget.existing?.categoryType ?? MemoryCategoryType.personalPreferences;
  String? _errText;

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _contentCtrl.text.trim();
    if (text.length < 2) {
      setState(() => _errText = 'Enter at least 2 characters.');
      return;
    }
    final notifier = ref.read(memoryControllerProvider.notifier);
    final err = widget.existing == null
        ? await notifier.addMemory(
            category: _selectedCat.wireName,
            content: text,
          )
        : await notifier.updateMemory(
            widget.existing!.id,
            category: _selectedCat.wireName,
            content: text,
            userApproved: true,
          );
    if (!mounted) return;
    if (err != null) {
      setState(() => _errText = err);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Memory' : 'Edit Memory'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DropdownButtonFormField<MemoryCategoryType>(
            initialValue: _selectedCat,
            items: MemoryCategoryType.values
                .map(
                  (c) => DropdownMenuItem<MemoryCategoryType>(
                    value: c,
                    child: Text(c.label),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedCat = val);
            },
            decoration: const InputDecoration(labelText: 'Category'),
          ),
          const SizedBox(height: AppSpacing.s12),
          TextField(
            controller: _contentCtrl,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Memory fact or preference',
              hintText: 'e.g., Prefer concise code examples in Python',
              errorText: _errText,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
