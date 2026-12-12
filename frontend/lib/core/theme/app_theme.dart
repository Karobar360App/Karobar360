import 'package:flutter/material.dart';

/// Executive "Obsidian & Emerald" dark theme for Karobar360.
///
/// One palette is used everywhere: deep obsidian background, slate cards,
/// crisp slate borders, off-white text, emerald for cash/profit, crimson for
/// udhaar/overdue alerts and amber gold for credit signals.
abstract final class AppTheme {
  static const obsidian = Color(0xFF0B111E);
  static const slate = Color(0xFF131C2E);
  static const slateSunken = Color(0xFF0F1A2B);
  static const border = Color(0xFF1E293B);
  static const text = Color(0xFFF1F5F9);
  static const emerald = Color(0xFF10B981);
  static const crimson = Color(0xFFEF4444);
  static const amber = Color(0xFFF59E0B);

  /// Semantic money colours shared by the dashboard, POS and lists.
  static const cash = emerald;
  static const healthyStock = emerald;
  static const profit = emerald;
  static const udhaar = crimson;
  static const overdue = crimson;
  static const lowStock = crimson;
  static const credit = amber;

  static final ColorScheme scheme =
      ColorScheme.fromSeed(
        seedColor: emerald,
        brightness: Brightness.dark,
      ).copyWith(
        primary: emerald,
        onPrimary: const Color(0xFF04120C),
        secondary: amber,
        onSecondary: const Color(0xFF1B1200),
        tertiary: emerald,
        error: crimson,
        onError: Colors.white,
        surface: slate,
        onSurface: text,
        surfaceContainerHighest: slateSunken,
        outline: border,
        outlineVariant: border,
        shadow: Colors.black,
      );

  static const _cardShape = RoundedRectangleBorder(
    side: BorderSide(color: border),
    borderRadius: BorderRadius.all(Radius.circular(18)),
  );

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'NotoNaskhArabic',
      fontFamilyFallback: const ['Roboto'],
      colorScheme: scheme,
      scaffoldBackgroundColor: obsidian,
      canvasColor: obsidian,
      dividerColor: border,
      splashColor: emerald.withValues(alpha: 0.10),
      highlightColor: Colors.transparent,
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidian,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: const CardThemeData(
        color: slate,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: _cardShape,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: slate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: border),
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: slate,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: slate,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: border),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: slate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: border),
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: slate,
        indicatorColor: Color(0x2610B981),
        selectedIconTheme: IconThemeData(color: emerald),
        unselectedIconTheme: IconThemeData(color: Color(0xFF94A3B8)),
        selectedLabelTextStyle: TextStyle(
          color: text,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: Color(0xFF94A3B8)),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: slate,
        indicatorColor: Color(0x2610B981),
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: slate),
      dividerTheme: const DividerThemeData(color: border, thickness: 1),
      listTileTheme: const ListTileThemeData(
        iconColor: Color(0xFF94A3B8),
        textColor: text,
      ),
      iconTheme: const IconThemeData(color: Color(0xFFCBD5E1)),
      textTheme: ThemeData(
        brightness: Brightness.dark,
      ).textTheme.apply(bodyColor: text, displayColor: text),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: slateSunken,
        hintStyle: const TextStyle(color: Color(0xFF7C8AA3)),
        labelStyle: const TextStyle(color: Color(0xFFB6C2D4)),
        prefixIconColor: const Color(0xFF94A3B8),
        suffixIconColor: const Color(0xFF94A3B8),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: emerald, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: crimson),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: crimson, width: 1.4),
        ),
      ),
      chipTheme: ThemeData(brightness: Brightness.dark).chipTheme.copyWith(
        backgroundColor: slateSunken,
        selectedColor: emerald.withValues(alpha: 0.18),
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: text),
        secondaryLabelStyle: const TextStyle(color: emerald),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: slateSunken,
          foregroundColor: const Color(0xFFB6C2D4),
          selectedBackgroundColor: emerald.withValues(alpha: 0.18),
          selectedForegroundColor: emerald,
          side: const BorderSide(color: border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: emerald,
          foregroundColor: const Color(0xFF04120C),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: text,
          side: const BorderSide(color: border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: emerald,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF1B2740),
        contentTextStyle: TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: emerald),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? emerald
              : const Color(0xFF64748B),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? emerald.withValues(alpha: 0.30)
              : slateSunken,
        ),
      ),
    );
  }
}
