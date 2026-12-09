import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _forest = Color(0xFF174B3A);
  static const _warmWhite = Color(0xFFFAF9F5);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: _forest,
      brightness: Brightness.light,
      surface: _warmWhite,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoNaskhArabic',
      fontFamilyFallback: const ['Roboto'],
      colorScheme: scheme,
      scaffoldBackgroundColor: _warmWhite,
      appBarTheme: const AppBarTheme(
        backgroundColor: _warmWhite,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: _warmWhite,
        indicatorColor: scheme.secondaryContainer,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
