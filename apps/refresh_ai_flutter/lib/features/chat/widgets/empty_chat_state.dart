import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_brand_mark.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ChatSuggestion {
  const ChatSuggestion({
    required this.title,
    required this.subtitle,
    required this.prompt,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final String prompt;
  final IconData icon;
}

class EmptyChatState extends StatelessWidget {
  const EmptyChatState({
    super.key,
    required this.onSelectPrompt,
  });

  final ValueChanged<String> onSelectPrompt;

  static const List<ChatSuggestion> suggestions = <ChatSuggestion>[
    ChatSuggestion(
      title: 'Deep Focus Routine',
      subtitle: 'Build a realistic daily study & deep work cadence',
      prompt: 'Help me design a realistic 90-minute deep work schedule for weekdays.',
      icon: Icons.bolt_rounded,
    ),
    ChatSuggestion(
      title: 'Strength & Recovery',
      subtitle: 'Structured 4-day training split with clear assumptions',
      prompt: 'Suggest a balanced 4-day strength training split and recovery tips.',
      icon: Icons.fitness_center_rounded,
    ),
    ChatSuggestion(
      title: 'Code Architecture',
      subtitle: 'Compare FastAPI + PostgreSQL layering & patterns',
      prompt: 'Explain clean repository and service layering in FastAPI with an example.',
      icon: Icons.code_rounded,
    ),
    ChatSuggestion(
      title: 'Memory Setup',
      subtitle: 'Save communication preferences for future chats',
      prompt: 'What preferences are helpful to store in my REFRESH AI long-term memory?',
      icon: Icons.psychology_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const RefreshAiBrandMark(size: 68),
              const SizedBox(height: AppSpacing.s16),
              Text(
                AppConfig.appName,
                style: AppTypography.displayTitle.copyWith(
                  color: palette.textPrimary,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              Text(
                AppConfig.tagline,
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  color: palette.accent,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                'Private, memory-controlled personal intelligence powered by Gemini through your REFRESH AI backend.',
                textAlign: TextAlign.center,
                style: AppTypography.body.copyWith(color: palette.textSecondary),
              ),
              const SizedBox(height: AppSpacing.s24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 560;
                  final cardWidth = wide
                      ? (constraints.maxWidth - AppSpacing.s12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: AppSpacing.s12,
                    runSpacing: AppSpacing.s12,
                    children: suggestions.map((item) {
                      return SizedBox(
                        width: cardWidth,
                        child: RefreshSurfaceCard(
                          onTap: () => onSelectPrompt(item.prompt),
                          padding: const EdgeInsets.all(AppSpacing.s16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: palette.accentTint,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(item.icon, size: 18, color: palette.accent),
                              ),
                              const SizedBox(width: AppSpacing.s12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      item.title,
                                      style: AppTypography.sectionHeading.copyWith(
                                        fontSize: 14,
                                        color: palette.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.subtitle,
                                      style: AppTypography.label.copyWith(
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

