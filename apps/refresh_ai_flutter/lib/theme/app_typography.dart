import 'package:material_ui/material_ui.dart';

abstract final class AppTypography {
  static const String displayFontFamily = 'PlusJakartaSans';
  static const String bodyFontFamily = 'Inter';

  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static const TextStyle displayTitle = TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    height: 1.15,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.35,
    height: 1.2,
  );

  static const TextStyle sectionHeading = TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    height: 1.25,
  );

  static const TextStyle body = TextStyle(
    fontFamily: bodyFontFamily,
    fontSize: 14.5,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static const TextStyle label = TextStyle(
    fontFamily: bodyFontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.3,
    fontFeatures: tabular,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: bodyFontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.3,
    fontFeatures: tabular,
  );

  static const TextStyle metricValue = TextStyle(
    fontFamily: displayFontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    height: 1.1,
    fontFeatures: tabular,
  );
}

