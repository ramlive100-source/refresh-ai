import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/settings/settings_models.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';

class SettingsState {
  const SettingsState({
    this.preferences = const UserPreferencesModel(),
    this.refreshIntegrationAvailable = false,
    this.sidebarCollapsed = false,
    this.loading = false,
    this.saving = false,
    this.errorMessage,
  });

  final UserPreferencesModel preferences;
  final bool refreshIntegrationAvailable;
  final bool sidebarCollapsed;
  final bool loading;
  final bool saving;
  final String? errorMessage;

  SettingsState copyWith({
    UserPreferencesModel? preferences,
    bool? refreshIntegrationAvailable,
    bool? sidebarCollapsed,
    bool? loading,
    bool? saving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SettingsState(
      preferences: preferences ?? this.preferences,
      refreshIntegrationAvailable:
          refreshIntegrationAvailable ?? this.refreshIntegrationAvailable,
      sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
      loading: loading ?? this.loading,
      saving: saving ?? this.saving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    Future.microtask(_loadLocalPrefs);
    final (isAuthenticated, _) = ref.watch(
      authControllerProvider.select((s) => (s.isAuthenticated, s.user?.id)),
    );
    if (isAuthenticated) {
      Future.microtask(refreshFromBackend);
    }
    return const SettingsState();
  }

  Future<void> _loadLocalPrefs() async {
    final store = ref.read(localPreferencesStoreProvider);
    final savedTheme = await store.getThemeMode();
    final collapsed = await store.getSidebarCollapsed();
    state = state.copyWith(
      preferences: state.preferences.copyWith(
        theme: savedTheme != null ? RefreshAiThemeMode.fromWire(savedTheme) : null,
      ),
      sidebarCollapsed: collapsed,
    );
  }

  Future<void> refreshFromBackend() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final bundle = await ref.read(settingsRepositoryProvider).getSettings();
      await ref.read(localPreferencesStoreProvider).setThemeMode(bundle.preferences.theme.wireName);
      state = state.copyWith(
        preferences: bundle.preferences,
        refreshIntegrationAvailable: bundle.refreshIntegrationAvailable,
        loading: false,
      );
      ref.read(authControllerProvider.notifier).updateLocalUserProfile(bundle.user);
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }

  Future<void> toggleSidebarCollapsed() async {
    final next = !state.sidebarCollapsed;
    state = state.copyWith(sidebarCollapsed: next);
    await ref.read(localPreferencesStoreProvider).setSidebarCollapsed(next);
  }

  Future<bool> updateSettings({
    String? displayName,
    String? photoUrl,
    RefreshAiThemeMode? theme,
    String? language,
    String? responseStyle,
    bool? memoryEnabled,
    bool? memoryAutoSuggest,
    bool? refreshIntegrationConsent,
  }) async {
    if (theme != null) {
      state = state.copyWith(
        preferences: state.preferences.copyWith(theme: theme),
      );
      await ref.read(localPreferencesStoreProvider).setThemeMode(theme.wireName);
    }

    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      return true;
    }

    state = state.copyWith(saving: true, clearError: true);
    try {
      final bundle = await ref.read(settingsRepositoryProvider).updateSettings(
            displayName: displayName,
            photoUrl: photoUrl,
            theme: theme?.wireName,
            language: language,
            responseStyle: responseStyle,
            memoryEnabled: memoryEnabled,
            memoryAutoSuggest: memoryAutoSuggest,
            refreshIntegrationConsent: refreshIntegrationConsent,
          );
      state = state.copyWith(
        preferences: bundle.preferences,
        refreshIntegrationAvailable: bundle.refreshIntegrationAvailable,
        saving: false,
      );
      ref.read(authControllerProvider.notifier).updateLocalUserProfile(bundle.user);
      return true;
    } on ApiException catch (err) {
      state = state.copyWith(saving: false, errorMessage: err.message);
      return false;
    } catch (err) {
      state = state.copyWith(saving: false, errorMessage: err.toString());
      return false;
    }
  }
}
