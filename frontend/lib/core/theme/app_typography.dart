import 'package:flutter/material.dart';

class AppTypography {
  static const String sansFontFamily = 'IBMPlexSans';
  static const String monoFontFamily = 'IBMPlexMono';

  static TextTheme getLightTextTheme() {
    return _buildTextTheme(ThemeData.light().textTheme);
  }

  static TextTheme getDarkTextTheme() {
    return _buildTextTheme(ThemeData.dark().textTheme);
  }

  static TextStyle _sansStyle(
    TextStyle? base, {
    required FontWeight fontWeight,
    double? letterSpacing,
  }) {
    return (base ?? const TextStyle()).copyWith(
      fontFamily: sansFontFamily,
      fontFamilyFallback: const ['sans-serif'],
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
    );
  }

  static TextTheme _buildTextTheme(TextTheme base) {
    final themedBase = base.apply(fontFamily: sansFontFamily);
    return themedBase.copyWith(
      displayLarge: _sansStyle(
        themedBase.displayLarge,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.0,
      ),
      displayMedium: _sansStyle(
        themedBase.displayMedium,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      displaySmall: _sansStyle(
        themedBase.displaySmall,
        fontWeight: FontWeight.w600,
      ),
      headlineLarge: _sansStyle(
        themedBase.headlineLarge,
        fontWeight: FontWeight.w600,
      ),
      headlineMedium: _sansStyle(
        themedBase.headlineMedium,
        fontWeight: FontWeight.w600,
      ),
      headlineSmall: _sansStyle(
        themedBase.headlineSmall,
        fontWeight: FontWeight.w500,
      ),
      titleLarge: _sansStyle(
        themedBase.titleLarge,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: _sansStyle(
        themedBase.titleMedium,
        fontWeight: FontWeight.w500,
      ),
      titleSmall: _sansStyle(
        themedBase.titleSmall,
        fontWeight: FontWeight.w500,
      ),
      bodyLarge: _sansStyle(
        themedBase.bodyLarge,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: _sansStyle(
        themedBase.bodyMedium,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: _sansStyle(
        themedBase.bodySmall,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: _sansStyle(
        themedBase.labelLarge,
        fontWeight: FontWeight.w500,
      ),
      labelMedium: _sansStyle(
        themedBase.labelMedium,
        fontWeight: FontWeight.w500,
      ),
      labelSmall: _sansStyle(
        themedBase.labelSmall,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  /// Use this for financial data, numbers, or code blocks.
  static TextStyle get monoTextStyle => const TextStyle(
        fontFamily: monoFontFamily,
        fontFamilyFallback: ['monospace'],
      );

  /// Merges IBM Plex Mono typography onto a base theme [TextStyle] while preserving theme colors and sizes.
  static TextStyle monoStyle(
    TextStyle? base, {
    FontWeight? fontWeight,
    Color? color,
  }) {
    final merged = (base ?? const TextStyle()).merge(monoTextStyle);
    return merged.copyWith(
      fontWeight: fontWeight ?? base?.fontWeight,
      color: color ?? base?.color,
    );
  }
}
