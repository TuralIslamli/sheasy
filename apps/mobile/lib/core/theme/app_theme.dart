import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sheasy/core/theme/tokens.dart';

class AppTheme {
  static const _blue = Color(0xFF3B82F6);
  static const _cyan = Color(0xFF06B6D4);

  static ThemeData get dark => _withInter(ThemeData(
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
        appBarTheme: _appBarTheme,
        switchTheme: _switchTheme(AppTokens.dark),
      ));

  static ThemeData get light => _withInter(ThemeData(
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
        appBarTheme: _appBarTheme,
        switchTheme: _switchTheme(AppTokens.light),
      ));

  /// Text styled by the theme (buttons, dialogs, bottom messages) in Inter too.
  /// The sizes and weights go in first: google_fonts picks the font file by
  /// the weight. Material needs only 400 and 500, both are bundled.
  static ThemeData _withInter(ThemeData base) => base.copyWith(
        textTheme: GoogleFonts.interTextTheme(
            base.typography.englishLike.merge(base.textTheme)),
      );

  static SwitchThemeData _switchTheme(AppTokens t) => SwitchThemeData(
        thumbColor: WidgetStatePropertyAll(t.textOnAccent),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? t.accentFill : t.borderStrong),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.transparent
                : s.contains(WidgetState.disabled)
                    ? t.borderStrong
                    : t.textSecondary),
        trackOutlineWidth: const WidgetStatePropertyAll(AppSize.borderWidth),
      );

  /// The header keeps its colour when the screen scrolls under it (TECH-168).
  static const _appBarTheme = AppBarTheme(scrolledUnderElevation: 0);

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
