import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/settings/settings_models.dart';

class SettingsRepository {
  const SettingsRepository(this._api);

  final ApiClient _api;

  Future<SettingsBundle> getSettings() async {
    final decoded = await _api.getJson('/api/v1/settings');
    return SettingsBundle.fromJson(decoded as Map<String, dynamic>);
  }

  Future<SettingsBundle> updateSettings({
    String? displayName,
    String? photoUrl,
    String? theme,
    String? language,
    String? responseStyle,
    bool? memoryEnabled,
    bool? memoryAutoSuggest,
    bool? refreshIntegrationConsent,
  }) async {
    final decoded = await _api.patchJson(
      '/api/v1/settings',
      body: <String, dynamic>{
        'display_name': ?displayName,
        'photo_url': ?photoUrl,
        'theme': ?theme,
        'language': ?language,
        'response_style': ?responseStyle,
        'memory_enabled': ?memoryEnabled,
        'memory_auto_suggest': ?memoryAutoSuggest,
        'refresh_integration_consent': ?refreshIntegrationConsent,
      },
    );
    return SettingsBundle.fromJson(decoded as Map<String, dynamic>);
  }
}
