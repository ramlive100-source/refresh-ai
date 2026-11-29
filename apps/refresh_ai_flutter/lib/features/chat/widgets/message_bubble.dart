import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/features/chat/chat_models.dart';
import 'package:refresh_ai_flutter/features/chat/widgets/markdown_message_view.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.onRegenerate,
    this.onRate,
  });

  final ChatMessageModel message;
  final VoidCallback? onRetry;
  final VoidCallback? onRegenerate;
  final ValueChanged<int>? onRate;

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final isUser = message.isUser;
    final align = isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bubbleColor = isUser
        ? palette.accent
        : (message.isFailed
            ? palette.danger.withValues(alpha: 0.09)
            : palette.surfacePrimary);
    final borderColor = isUser
        ? palette.accentDeep
        : (message.isFailed
            ? palette.danger.withValues(alpha: 0.45)
            : palette.borderHairline);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth > 720
            ? 640.0
            : constraints.maxWidth * 0.88;

        return Column(
          crossAxisAlignment: align,
          children: <Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s16,
                  vertical: AppSpacing.s12,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(AppSpacing.radiusCard),
                    topRight: const Radius.circular(AppSpacing.radiusCard),
                    bottomLeft: Radius.circular(isUser ? AppSpacing.radiusCard : 4),
                    bottomRight: Radius.circular(isUser ? 4 : AppSpacing.radiusCard),
                  ),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          isUser ? 'YOU' : 'REFRESH AI',
                          style: AppTypography.caption.copyWith(
                            letterSpacing: 0.7,
                            fontWeight: FontWeight.w600,
                            color: isUser
                                ? palette.onAccent.withValues(alpha: 0.85)
                                : palette.silverMetallic,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.s8),
                        Text(
                          _formatTime(message.createdAt),
                          style: AppTypography.caption.copyWith(
                            color: isUser
                                ? palette.onAccent.withValues(alpha: 0.7)
                                : palette.textMuted,
                          ),
                        ),
                        if (message.isStreaming) ...<Widget>[
                          const SizedBox(width: AppSpacing.s8),
                          SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: palette.accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s8),
                    if (message.content.isEmpty && message.isStreaming)
                      Text(
                        'Generating response…',
                        style: AppTypography.body.copyWith(
                          color: palette.textSecondary,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                    else
                      MarkdownMessageView(
                        content: message.content,
                        isUser: isUser,
                      ),
                    if (message.isCancelled) ...<Widget>[
                      const SizedBox(height: AppSpacing.s8),
                      Text(
                        'Generation stopped before completion.',
                        style: AppTypography.caption.copyWith(color: palette.warning),
                      ),
                    ],
                    if (message.isFailed && message.errorMessage != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.s8),
                      Text(
                        message.errorMessage!,
                        style: AppTypography.caption.copyWith(color: palette.danger),
                      ),
                    ],
                    if (!isUser && !message.isStreaming) ...<Widget>[
                      const SizedBox(height: AppSpacing.s8),
                      Wrap(
                        spacing: AppSpacing.s4,
                        runSpacing: AppSpacing.s4,
                        children: <Widget>[
                          if (message.content.isNotEmpty)
                            _ActionChipButton(
                              icon: Icons.copy_rounded,
                              label: 'Copy',
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: message.content));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Response copied')),
                                );
                              },
                            ),
                          if (onRegenerate != null)
                            _ActionChipButton(
                              icon: Icons.refresh_rounded,
                              label: 'Regenerate',
                              onTap: onRegenerate!,
                            ),
                          if (message.isFailed && onRetry != null)
                            _ActionChipButton(
                              icon: Icons.replay_rounded,
                              label: 'Retry',
                              highlight: true,
                              onTap: onRetry!,
                            ),
                          if (!message.isFailed && onRate != null && !message.id.startsWith('local-')) ...<Widget>[
                            _ActionChipButton(
                              icon: message.feedbackRating == 5
                                  ? Icons.thumb_up_rounded
                                  : Icons.thumb_up_outlined,
                              label: 'Helpful',
                              selected: message.feedbackRating == 5,
                              onTap: () => onRate!(5),
                            ),
                            _ActionChipButton(
                              icon: message.feedbackRating == 1
                                  ? Icons.thumb_down_rounded
                                  : Icons.thumb_down_outlined,
                              label: 'Issue',
                              selected: message.feedbackRating == 1,
                              onTap: () => onRate!(1),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlight = false,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final color = highlight
        ? palette.danger
        : (selected ? palette.accent : palette.textSecondary);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label, style: AppTypography.caption.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

