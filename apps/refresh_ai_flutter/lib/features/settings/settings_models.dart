import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';

class UserPreferencesModel {
  const UserPreferencesModel({
    this.theme = RefreshAiThemeMode.redBlack,
    this.language = 'en',
    this.responseStyle = 'balanced',
    this.memoryEnabled = true,
    this.memoryAutoSuggest = true,
    this.refreshIntegrationConsent = false,
  });

  final RefreshAiThemeMode theme;
  final String language;
  final String responseStyle;
  final bool memoryEnabled;
  final bool memoryAutoSuggest;
  final bool refreshIntegrationConsent;

  UserPreferencesModel copyWith({
    RefreshAiThemeMode? theme,
    String? language,
    String? responseStyle,
    bool? memoryEnabled,
    bool? memoryAutoSuggest,
    bool? refreshIntegrationConsent,
  }) {
    return UserPreferencesModel(
      theme: theme ?? this.theme,
      language: language ?? this.language,
      responseStyle: responseStyle ?? this.responseStyle,
      memoryEnabled: memoryEnabled ?? this.memoryEnabled,
      memoryAutoSuggest: memoryAutoSuggest ?? this.memoryAutoSuggest,
      refreshIntegrationConsent:
          refreshIntegrationConsent ?? this.refreshIntegrationConsent,
    );
  }

  factory UserPreferencesModel.fromJson(Map<String, dynamic> json) =>
      UserPreferencesModel(
        theme: RefreshAiThemeMode.fromWire(json['theme'] as String?),
        language: (json['language'] as String?) ?? 'en',
        responseStyle: (json['response_style'] as String?) ?? 'balanced',
        memoryEnabled: (json['memory_enabled'] as bool?) ?? true,
        memoryAutoSuggest: (json['memory_auto_suggest'] as bool?) ?? true,
        refreshIntegrationConsent:
            (json['refresh_integration_consent'] as bool?) ?? false,
      );
}

class SettingsBundle {
  const SettingsBundle({
    required this.user,
    required this.preferences,
    required this.refreshIntegrationAvailable,
  });

  final AuthUserProfile user;
  final UserPreferencesModel preferences;
  final bool refreshIntegrationAvailable;

  factory SettingsBundle.fromJson(Map<String, dynamic> json) => SettingsBundle(
        user: AuthUserProfile.fromJson(json['user'] as Map<String, dynamic>),
        preferences: UserPreferencesModel.fromJson(
          (json['preferences'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        ),
        refreshIntegrationAvailable:
            (json['refresh_integration_available'] as bool?) ?? false,
      );
}

