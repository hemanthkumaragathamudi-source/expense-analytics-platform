import 'package:flutter/material.dart';

class AppColors {
  // Common Colors
  static const Color black = Color(0xFF111111);
  static const Color white = Color(0xFFFFFFFF);
  static const Color transparent = Colors.transparent;

  // Grays (Light to Dark)
  static const Color gray50 = Color(0xFFF9FAFB);
  static const Color gray100 = Color(0xFFF3F4F6);
  static const Color gray200 = Color(0xFFE5E7EB);
  static const Color gray300 = Color(0xFFD1D5DB);
  static const Color gray400 = Color(0xFF9CA3AF);
  static const Color gray500 = Color(0xFF6B7280);
  static const Color gray600 = Color(0xFF4B5563);
  static const Color gray700 = Color(0xFF374151);
  static const Color gray800 = Color(0xFF1F2937);
  static const Color gray900 = Color(0xFF111827);

  // Semantic Colors
  static const Color errorLight = Color(0xFFDC2626);
  static const Color errorDark = Color(0xFFF87171);
  static const Color errorContainerLight = Color(0xFFFEE2E2);
  static const Color onErrorContainerLight = Color(0xFF7F1D1D);
  static const Color errorContainerDark = Color(0xFF5C1919);
  static const Color onErrorContainerDark = Color(0xFFFECACA);
  static const Color successLight = Color(0xFF16A34A);
  static const Color successDark = Color(0xFF4ADE80);

  // Light Theme Specific
  static const Color backgroundLight = gray50;
  static const Color surfaceLight = white;
  static const Color surfaceContainerLowLight = gray100;
  static const Color surfaceContainerHighestLight = gray200;
  static const Color textPrimaryLight = gray900;
  static const Color textSecondaryLight = gray600;
  static const Color borderLight = gray200;
  static const Color outlineLight = gray300;
  static const Color primaryLight = black;
  static const Color onPrimaryLight = white;
  static const Color primaryContainerLight = gray200;
  static const Color onPrimaryContainerLight = gray900;

  // Dark Theme Specific
  static const Color backgroundDark = gray900;
  static const Color surfaceDark = gray800;
  static const Color surfaceContainerLowDark = gray800;
  static const Color surfaceContainerHighestDark = gray700;
  static const Color textPrimaryDark = gray50;
  static const Color textSecondaryDark = gray400;
  static const Color borderDark = gray700;
  static const Color outlineDark = gray600;
  static const Color primaryDark = white;
  static const Color onPrimaryDark = black;
  static const Color primaryContainerDark = gray700;
  static const Color onPrimaryContainerDark = gray50;

  static Color income(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? successDark : successLight;

  static Color onSuccess(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? onPrimaryDark : onPrimaryLight;

  static List<Color> chartPalette(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const [
        gray50,
        gray200,
        gray300,
        gray400,
        gray500,
        gray600,
      ];
    }
    return const [
      gray900,
      gray800,
      gray700,
      gray600,
      gray500,
      gray400,
    ];
  }
}
