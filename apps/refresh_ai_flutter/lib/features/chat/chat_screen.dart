import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/features/chat/widgets/chat_composer.dart';
import 'package:refresh_ai_flutter/features/chat/widgets/empty_chat_state.dart';
import 'package:refresh_ai_flutter/features/chat/widgets/message_bubble.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.conversationId});

  final String? conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _maybeLoadConversation();
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _maybeLoadConversation();
    }
  }

  void _maybeLoadConversation() {
    final id = widget.conversationId;
    if (id != null && id.isNotEmpty) {
      Future.microtask(
        () => ref.read(chatControllerProvider.notifier).loadConversation(id),
      );
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty) return;
    if (preset == null) {
      _inputCtrl.clear();
    }
    final ok = await ref.read(chatControllerProvider.notifier).sendPrompt(text);
    if (!mounted) return;
    if (!ok && preset == null && _inputCtrl.text.isEmpty) {
      _inputCtrl.text = text;
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final chatState = ref.watch(chatControllerProvider);

    ref.listen<int>(
      chatControllerProvider.select((s) => s.messages.length),
      (prev, next) {
        if (next > (prev ?? 0)) {
          _scrollToBottom();
        }
      },
    );
    ref.listen<int>(
      chatControllerProvider.select(
        (s) => s.messages.isEmpty ? 0 : s.messages.last.content.length,
      ),
      (prev, next) {
        if (chatState.streaming && next > (prev ?? 0)) {
          _scrollToBottom();
        }
      },
    );

    final pendingCandidates = chatState.memoryCandidates
        .where((c) => !c.resolved)
        .toList();

    return Column(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s12,
          ),
          decoration: BoxDecoration(
            color: palette.bgSecondary,
            border: Border(bottom: BorderSide(color: palette.borderHairline)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      chatState.conversation?.title ?? 'New Conversation',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sectionHeading.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                    if (chatState.activeToolNotice != null)
                      Text(
                        chatState.activeToolNotice!,
                        style: AppTypography.caption.copyWith(color: palette.accent),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'History',
                icon: const Icon(Icons.history_rounded, size: 20),
                onPressed: () => context.go('/history'),
              ),
              const SizedBox(width: AppSpacing.s4),
              FilledButton.icon(
                onPressed: chatState.streaming
                    ? null
                    : () {
                        ref.read(chatControllerProvider.notifier).startNewConversation();
                        context.go('/chat');
                      },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Chat'),
              ),
            ],
          ),
        ),
        if (chatState.errorMessage != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s16,
              vertical: AppSpacing.s8,
            ),
            color: palette.danger.withValues(alpha: 0.12),
            child: Row(
              children: <Widget>[
                Icon(Icons.error_outline_rounded, size: 18, color: palette.danger),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    chatState.errorMessage!,
                    style: AppTypography.label.copyWith(color: palette.textPrimary),
                  ),
                ),
                if (chatState.failedPrompt != null)
                  TextButton(
                    onPressed: () =>
                        ref.read(chatControllerProvider.notifier).retryLastFailed(),
                    child: const Text('Retry'),
                  ),
              ],
            ),
          ),
        if (pendingCandidates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s8,
              AppSpacing.s16,
              0,
            ),
            child: RefreshSurfaceCard(
              borderColor: palette.accent.withValues(alpha: 0.45),
              padding: const EdgeInsets.all(AppSpacing.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Suggested Memory (Requires Your Approval)',
                    style: AppTypography.caption.copyWith(
                      color: palette.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  for (final cand in pendingCandidates)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '[${cand.category}] ${cand.content}',
                              style: AppTypography.label.copyWith(
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(chatControllerProvider.notifier)
                                .dismissMemoryCandidate(cand),
                            child: const Text('Dismiss'),
                          ),
                          FilledButton(
                            onPressed: () => ref
                                .read(chatControllerProvider.notifier)
                                .approveMemoryCandidate(cand),
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: chatState.loading
              ? const Center(child: CircularProgressIndicator())
              : chatState.messages.isEmpty
                  ? EmptyChatState(onSelectPrompt: _send)
                  : ListView.separated(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s16,
                        vertical: AppSpacing.s16,
                      ),
                      itemCount: chatState.messages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s12),
                      itemBuilder: (context, index) {
                        final msg = chatState.messages[index];
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 820),
                            child: MessageBubble(
                              message: msg,
                              onRetry: msg.isFailed
                                  ? () => ref
                                      .read(chatControllerProvider.notifier)
                                      .retryFailedMessage(msg)
                                  : null,
                              onRegenerate: !msg.isUser && !chatState.streaming
                                  ? () => ref
                                      .read(chatControllerProvider.notifier)
                                      .regenerateAssistantMessage(msg)
                                  : null,
                              onRate: !msg.isUser && !msg.isStreaming && !msg.isFailed
                                  ? (rating) => ref
                                      .read(chatControllerProvider.notifier)
                                      .submitMessageFeedback(msg, rating)
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
        ),
        ChatComposer(
          controller: _inputCtrl,
          focusNode: _focusNode,
          streaming: chatState.streaming,
          onSend: () => _send(),
          onStop: () => ref.read(chatControllerProvider.notifier).stopGeneration(),
        ),
      ],
    );
  }
}
