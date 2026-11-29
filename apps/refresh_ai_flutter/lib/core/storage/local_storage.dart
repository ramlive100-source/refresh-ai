import 'package:shared_preferences/shared_preferences.dart';

class LocalPreferencesStore {
  static const String _backendUrlKey = 'refresh_ai_backend_url';
  static const String _backendUrlBuildDefaultKey = 'refresh_ai_backend_url_build_default';
  static const String _themeKey = 'refresh_ai_theme_mode';
  static const String _sidebarCollapsedKey = 'refresh_ai_sidebar_collapsed';

  Future<String?> getBackendUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_backendUrlKey);
  }

  Future<void> setBackendUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backendUrlKey, url.trim());
  }

  Future<String?> getBackendUrlBuildDefault() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_backendUrlBuildDefaultKey);
  }

  Future<void> setBackendUrlBuildDefault(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backendUrlBuildDefaultKey, url.trim());
  }

  Future<String?> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeKey);
  }

  Future<void> setThemeMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode);
  }

  Future<bool> getSidebarCollapsed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_sidebarCollapsedKey) ?? false;
  }

  Future<void> setSidebarCollapsed(bool collapsed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sidebarCollapsedKey, collapsed);
  }
}

