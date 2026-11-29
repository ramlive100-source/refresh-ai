import 'package:material_ui/material_ui.dart';

enum RefreshAiThemeMode {
  redBlack('red_black', 'Red / Black', 'Near-black, charcoal & deep red'),
  darkNeutral('dark_neutral', 'Dark Neutral', 'Charcoal & brushed metallic silver'),
  light('light', 'Light', 'Crisp architectural alabaster & deep red');

  const RefreshAiThemeMode(this.wireName, this.title, this.subtitle);

  final String wireName;
  final String title;
  final String subtitle;

  static RefreshAiThemeMode fromWire(String? raw) {
    for (final mode in values) {
      if (mode.wireName == raw) return mode;
    }
    return RefreshAiThemeMode.redBlack;
  }
}

class RefreshAiPalette extends ThemeExtension<RefreshAiPalette> {
  const RefreshAiPalette({
    required this.mode,
    required this.brightness,
    required this.bgPrimary,
    required this.bgSecondary,
    required this.surfacePrimary,
    required this.surfaceSecondary,
    required this.surfaceElevated,
    required this.borderHairline,
    required this.borderStrong,
    required this.accent,
    required this.accentDeep,
    required this.accentTint,
    required this.onAccent,
    required this.silverMetallic,
    required this.silverBright,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.danger,
    required this.success,
    required this.warning,
    required this.codeBackground,
  });

  final RefreshAiThemeMode mode;
  final Brightness brightness;
  final Color bgPrimary;
  final Color bgSecondary;
  final Color surfacePrimary;
  final Color surfaceSecondary;
  final Color surfaceElevated;
  final Color borderHairline;
  final Color borderStrong;
  final Color accent;
  final Color accentDeep;
  final Color accentTint;
  final Color onAccent;
  final Color silverMetallic;
  final Color silverBright;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color danger;
  final Color success;
  final Color warning;
  final Color codeBackground;

  static const RefreshAiPalette redBlack = RefreshAiPalette(
    mode: RefreshAiThemeMode.redBlack,
    brightness: Brightness.dark,
    bgPrimary: Color(0xFF060709),
    bgSecondary: Color(0xFF0E1014),
    surfacePrimary: Color(0xFF14171E),
    surfaceSecondary: Color(0xFF1B1F28),
    surfaceElevated: Color(0xFF222732),
    borderHairline: Color(0xFF282C36),
    borderStrong: Color(0xFF3A404D),
    accent: Color(0xFFC81E3A),
    accentDeep: Color(0xFF881126),
    accentTint: Color(0x24C81E3A),
    onAccent: Color(0xFFF6F7F9),
    silverMetallic: Color(0xFFD4D8DF),
    silverBright: Color(0xFFECEFF4),
    textPrimary: Color(0xFFF4F5F7),
    textSecondary: Color(0xFF9AA1AE),
    textMuted: Color(0xFF6F7684),
    danger: Color(0xFFE5484D),
    success: Color(0xFF3FB97C),
    warning: Color(0xFFD99B4E),
    codeBackground: Color(0xFF0B0D11),
  );

  static const RefreshAiPalette darkNeutral = RefreshAiPalette(
    mode: RefreshAiThemeMode.darkNeutral,
    brightness: Brightness.dark,
    bgPrimary: Color(0xFF07080B),
    bgSecondary: Color(0xFF0F1116),
    surfacePrimary: Color(0xFF151820),
    surfaceSecondary: Color(0xFF1D212B),
    surfaceElevated: Color(0xFF252A36),
    borderHairline: Color(0xFF2B303B),
    borderStrong: Color(0xFF414858),
    accent: Color(0xFFD4D8DF),
    accentDeep: Color(0xFF8B93A1),
    accentTint: Color(0x1FD4D8DF),
    onAccent: Color(0xFF0A0C10),
    silverMetallic: Color(0xFFD4D8DF),
    silverBright: Color(0xFFF0F3F8),
    textPrimary: Color(0xFFF4F5F7),
    textSecondary: Color(0xFF9EA5B2),
    textMuted: Color(0xFF717886),
    danger: Color(0xFFE5484D),
    success: Color(0xFF3FB97C),
    warning: Color(0xFFD99B4E),
    codeBackground: Color(0xFF0B0D12),
  );

  static const RefreshAiPalette light = RefreshAiPalette(
    mode: RefreshAiThemeMode.light,
    brightness: Brightness.light,
    bgPrimary: Color(0xFFF5F6F8),
    bgSecondary: Color(0xFFFFFFFF),
    surfacePrimary: Color(0xFFFFFFFF),
    surfaceSecondary: Color(0xFFECEEF2),
    surfaceElevated: Color(0xFFE3E6EC),
    borderHairline: Color(0xFFD8DCE3),
    borderStrong: Color(0xFFB8BFC9),
    accent: Color(0xFFB81834),
    accentDeep: Color(0xFF7D0E22),
    accentTint: Color(0x18B81834),
    onAccent: Color(0xFFFFFFFF),
    silverMetallic: Color(0xFF6B7280),
    silverBright: Color(0xFF374151),
    textPrimary: Color(0xFF12141A),
    textSecondary: Color(0xFF4F5765),
    textMuted: Color(0xFF77808E),
    danger: Color(0xFFDC2626),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    codeBackground: Color(0xFF181B22),
  );

  static RefreshAiPalette fromMode(RefreshAiThemeMode mode) {
    switch (mode) {
      case RefreshAiThemeMode.redBlack:
        return redBlack;
      case RefreshAiThemeMode.darkNeutral:
        return darkNeutral;
      case RefreshAiThemeMode.light:
        return light;
    }
  }

  static RefreshAiPalette of(BuildContext context) =>
      Theme.of(context).extension<RefreshAiPalette>() ?? redBlack;

  @override
  RefreshAiPalette copyWith({RefreshAiThemeMode? mode}) =>
      mode != null ? fromMode(mode) : this;

  @override
  RefreshAiPalette lerp(covariant RefreshAiPalette? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

