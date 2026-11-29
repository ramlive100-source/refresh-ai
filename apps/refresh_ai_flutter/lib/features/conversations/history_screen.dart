import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/chat/chat_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _renameDialog(ConversationSummaryModel conv) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _RenameConversationDialog(initialTitle: conv.title),
    );
    if (updated != null && updated.isNotEmpty) {
      await ref
          .read(conversationsControllerProvider.notifier)
          .renameConversation(conv.id, updated);
    }
  }

  Future<void> _confirmDelete(ConversationSummaryModel conv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Conversation?'),
        content: Text('Delete "${conv.title}" permanently from your history?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(conversationsControllerProvider.notifier)
          .deleteConversation(conv.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final state = ref.watch(conversationsControllerProvider);
    final notifier = ref.read(conversationsControllerProvider.notifier);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Conversation History',
                      style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      ref.read(chatControllerProvider.notifier).startNewConversation();
                      context.go('/chat');
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Chat'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final searchField = TextField(
                    controller: _searchCtrl,
                    onChanged: notifier.setSearch,
                    decoration: const InputDecoration(
                      hintText: 'Search conversation titles…',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  );
                  final filterSegmented = SegmentedButton<String>(
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(value: 'active', label: Text('Active')),
                      ButtonSegment<String>(value: 'archived', label: Text('Archived')),
                      ButtonSegment<String>(value: 'all', label: Text('All')),
                    ],
                    selected: <String>{state.statusFilter},
                    onSelectionChanged: (sel) => notifier.setStatusFilter(sel.first),
                  );
                  if (constraints.maxWidth < 560) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        searchField,
                        const SizedBox(height: AppSpacing.s8),
                        filterSegmented,
                      ],
                    );
                  }
                  return Row(
                    children: <Widget>[
                      Expanded(child: searchField),
                      const SizedBox(width: AppSpacing.s8),
                      filterSegmented,
                    ],
                  );
                },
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
              Expanded(
                child: state.loading && state.items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : state.items.isEmpty
                        ? Center(
                            child: Text(
                              'No conversations match this filter yet.',
                              style: AppTypography.body.copyWith(color: palette.textSecondary),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: notifier.refresh,
                            child: ListView.separated(
                              itemCount: state.items.length + (state.hasMore ? 1 : 0),
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.s8),
                              itemBuilder: (context, idx) {
                                if (idx >= state.items.length) {
                                  return Center(
                                    child: OutlinedButton(
                                      onPressed: state.loadingMore ? null : notifier.loadMore,
                                      child: Text(
                                        state.loadingMore ? 'Loading…' : 'Load More',
                                      ),
                                    ),
                                  );
                                }
                                final conv = state.items[idx];
                                return RefreshSurfaceCard(
                                  onTap: () {
                                    ref
                                        .read(chatControllerProvider.notifier)
                                        .loadConversation(conv.id);
                                    context.go('/chat/${conv.id}');
                                  },
                                  child: Row(
                                    children: <Widget>[
                                      Icon(
                                        conv.isArchived
                                            ? Icons.archive_outlined
                                            : Icons.chat_bubble_outline_rounded,
                                        size: 20,
                                        color: conv.isArchived
                                            ? palette.textMuted
                                            : palette.accent,
                                      ),
                                      const SizedBox(width: AppSpacing.s12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text(
                                              conv.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.sectionHeading.copyWith(
                                                fontSize: 14.5,
                                                color: palette.textPrimary,
                                              ),
                                            ),
                                            if (conv.lastMessagePreview != null)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 3),
                                                child: Text(
                                                  conv.lastMessagePreview!,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppTypography.label.copyWith(
                                                    color: palette.textSecondary,
                                                  ),
                                                ),
                                              ),
                                            Padding(
                                              padding: const EdgeInsets.only(top: 4),
                                              child: Text(
                                                '${conv.messageCount} messages • ${conv.status.toUpperCase()}',
                                                style: AppTypography.caption.copyWith(
                                                  color: palette.textMuted,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (action) {
                                          if (action == 'rename') {
                                            _renameDialog(conv);
                                          } else if (action == 'archive') {
                                            notifier.toggleArchive(conv);
                                          } else if (action == 'delete') {
                                            _confirmDelete(conv);
                                          }
                                        },
                                        itemBuilder: (_) => <PopupMenuEntry<String>>[
                                          const PopupMenuItem<String>(
                                            value: 'rename',
                                            child: Text('Rename'),
                                          ),
                                          PopupMenuItem<String>(
                                            value: 'archive',
                                            child: Text(
                                              conv.isArchived ? 'Unarchive' : 'Archive',
                                            ),
                                          ),
                                          const PopupMenuItem<String>(
                                            value: 'delete',
                                            child: Text('Delete'),
                                          ),
                                        ],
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

class _RenameConversationDialog extends StatefulWidget {
  const _RenameConversationDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameConversationDialog> createState() =>
      _RenameConversationDialogState();
}

class _RenameConversationDialogState extends State<_RenameConversationDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialTitle);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename Conversation'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Title'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
