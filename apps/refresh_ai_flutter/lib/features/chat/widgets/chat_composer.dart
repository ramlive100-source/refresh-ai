import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.streaming,
    required this.onSend,
    required this.onStop,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool streaming;
  final VoidCallback onSend;
  final VoidCallback onStop;

  bool get _isDesktopOrWeb =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: palette.bgSecondary,
        border: Border(top: BorderSide(color: palette.borderHairline)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Focus(
                    onKeyEvent: (node, event) {
                      if (_isDesktopOrWeb &&
                          event is KeyDownEvent &&
                          (event.logicalKey == LogicalKeyboardKey.enter ||
                              event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                          !HardwareKeyboard.instance.isShiftPressed &&
                          !HardwareKeyboard.instance.isControlPressed) {
                        if (!streaming && controller.text.trim().isNotEmpty) {
                          onSend();
                        }
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      enabled: !streaming,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) {
                        if (!streaming && controller.text.trim().isNotEmpty) {
                          onSend();
                        }
                      },
                      style: AppTypography.body.copyWith(color: palette.textPrimary),
                      decoration: InputDecoration(
                        hintText: streaming
                            ? 'Streaming response… tap Stop to cancel'
                            : 'Ask REFRESH AI anything…',
                        filled: true,
                        fillColor: palette.surfacePrimary,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: palette.borderHairline),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final canSend = !streaming && value.text.trim().isNotEmpty;
                    return Semantics(
                      label: streaming ? 'Stop generation' : 'Send message',
                      button: true,
                      child: SizedBox(
                        height: 46,
                        width: 46,
                        child: FilledButton(
                          onPressed: streaming
                              ? onStop
                              : (canSend ? onSend : null),
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: streaming
                                ? palette.surfaceElevated
                                : (canSend ? palette.accent : palette.surfaceSecondary),
                            foregroundColor: streaming
                                ? palette.silverBright
                                : (canSend ? palette.onAccent : palette.textMuted),
                            shape: const CircleBorder(),
                          ),
                          child: Icon(
                            streaming ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                            size: 20,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

