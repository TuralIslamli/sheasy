import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/tokens.dart';

class AppTheme {
  static const _blue = Color(0xFF3B82F6);
  static const _cyan = Color(0xFF06B6D4);

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF000000),
        colorScheme: const ColorScheme.dark(
          primary: _blue,
          secondary: _cyan,
          surface: Color(0xFF0A0A0A),
          error: Color(0xFFEF4444),
        ),
        inputDecorationTheme: _inputTheme(isDark: true),
        snackBarTheme: _snackBarTheme,
      );

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: const ColorScheme.light(
          primary: _blue,
          secondary: _cyan,
          surface: Color(0xFFF9FAFB),
          error: Color(0xFFEF4444),
        ),
        inputDecorationTheme: _inputTheme(isDark: false),
        snackBarTheme: _snackBarTheme,
      );

  /// The bottom inset is from the bottom bar, the keyboard or the safe area:
  /// clear of «+», which sticks out of the bar (TECH-106).
  static const _snackBarTheme = SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    insetPadding:
        EdgeInsets.fromLTRB(AppSpace.s4, 0, AppSpace.s4, AppSpace.s6),
  );

  static InputDecorationTheme _inputTheme({required bool isDark}) =>
      InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF374151) : const Color(0xFFE5E7EB),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF374151) : const Color(0xFFE5E7EB),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _blue, width: 2),
        ),
      );
}
