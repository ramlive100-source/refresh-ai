import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class MarkdownMessageView extends StatelessWidget {
  const MarkdownMessageView({
    super.key,
    required this.content,
    required this.isUser,
  });

  final String content;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final textColor = isUser ? palette.onAccent : palette.textPrimary;

    final styleSheet = MarkdownStyleSheet(
      p: AppTypography.body.copyWith(color: textColor),
      h1: AppTypography.screenTitle.copyWith(color: textColor, fontSize: 19),
      h2: AppTypography.sectionHeading.copyWith(color: textColor, fontSize: 17),
      h3: AppTypography.sectionHeading.copyWith(color: textColor, fontSize: 15),
      listBullet: AppTypography.body.copyWith(color: textColor),
      strong: AppTypography.body.copyWith(color: textColor, fontWeight: FontWeight.w600),
      em: AppTypography.body.copyWith(color: textColor, fontStyle: FontStyle.italic),
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 13,
        color: isUser ? palette.onAccent : palette.silverBright,
        backgroundColor: isUser
            ? Colors.black.withValues(alpha: 0.25)
            : palette.codeBackground,
      ),
      codeblockDecoration: BoxDecoration(
        color: palette.codeBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
        border: Border.all(color: palette.borderStrong),
      ),
      blockquoteDecoration: BoxDecoration(
        color: palette.surfaceSecondary.withValues(alpha: 0.5),
        border: Border(
          left: BorderSide(color: palette.accent, width: 3),
        ),
      ),
    );

    return MarkdownBody(
      data: content,
      selectable: true,
      styleSheet: styleSheet,
      builders: <String, MarkdownElementBuilder>{
        'pre': _CodeBlockBuilder(palette: palette),
      },
    );
  }
}

class _CodeBlockBuilder extends MarkdownElementBuilder {
  _CodeBlockBuilder({required this.palette});

  final RefreshAiPalette palette;

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    String language = 'code';
    String codeText = element.textContent;

    if (element.children != null && element.children!.isNotEmpty) {
      final first = element.children!.first;
      if (first is md.Element && first.tag == 'code') {
        codeText = first.textContent;
        final cls = first.attributes['class'];
        if (cls != null && cls.startsWith('language-')) {
          language = cls.substring('language-'.length).trim();
          if (language.isEmpty) language = 'code';
        }
      }
    }

    return _CodeBlockCard(
      language: language,
      code: codeText.trimRight(),
      palette: palette,
    );
  }
}

class _CodeBlockCard extends StatefulWidget {
  const _CodeBlockCard({
    required this.language,
    required this.code,
    required this.palette,
  });

  final String language;
  final String code;
  final RefreshAiPalette palette;

  @override
  State<_CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<_CodeBlockCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: widget.palette.codeBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusInner),
        border: Border.all(color: widget.palette.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              border: Border(bottom: BorderSide(color: widget.palette.borderHairline)),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppSpacing.radiusInner),
              ),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  widget.language.toUpperCase(),
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFFA7B0BE),
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: _copy,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 14,
                          color: _copied
                              ? widget.palette.success
                              : const Color(0xFFD4D8DF),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'Copied' : 'Copy',
                          style: AppTypography.caption.copyWith(
                            color: _copied
                                ? widget.palette.success
                                : const Color(0xFFD4D8DF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              widget.code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                height: 1.45,
                color: Color(0xFFECEFF4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

