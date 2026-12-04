import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const darkScreenBg = Color(0xFF030712);
  static const darkSurface = Color(0xFF101828);
  static const darkSurfaceBorder = Color(0xFF1E2939);
  static const darkButtonBg = Color(0xFF1E2939);
  static const darkButtonBorder = Color(0xFF364153);
  static const darkTextPrimary = Color(0xFFF3F4F6);
  static const darkTextSecondary = Color(0xFF99A1AF);
  static const darkDivider = Color(0xFF1E2939);

  static const lightScreenBg = Color(0xFFFFFFFF);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceBorder = Color(0xFFE5E7EB);
  static const lightButtonBg = Color(0xFFF3F4F6);
  static const lightButtonBorder = Color(0xFFE5E7EB);
  static const lightTextPrimary = Color(0xFF111827);
  static const lightTextSecondary = Color(0xFF6B7280);
  static const lightDivider = Color(0xFFE5E7EB);

  static const white = Color(0xFFFFFFFF);
  static const blueLight = Color(0xFFDBEAFE);
  static const blue400 = Color(0xFF51A2FF);
  static const blue500 = Color(0xFF3B82F6);
  static const blue600 = Color(0xFF2563EB);
  static const blue700 = Color(0xFF1D4ED8);
  static const blue300 = Color(0xFF60A5FA);
  static const cyan600 = Color(0xFF0092B8);
  static const blueGradientStart = Color(0xFF2B7FFF);

  static const emerald500 = Color(0xFF10B981);
  static const emeraldIconBg = Color(0x4D004F3B);
  static const blueIconBg = Color(0x4D1C398E);

  static const red500 = Color(0xFFFB2C36);
  static const amber500 = Color(0xFFF59E0B);

  static const avatarPlaceholder = Color(0xFFE5E7EB);

  // Calendar (UI-02)
  static const calendarSelectedBg = Color(0xFF155DFC);
  static const weekdayLabel = Color(0xFF6A7282);
  static const weekendText = Color(0xFFFF637E);
  static const dayDot = blueGradientStart;
  static const badgeBlueBg = Color(0x331C398E);
  static const badgeBlueText = blue400;
  static const durationBadgeBg = Color(0xFF1E2939);
  static const todayPillBg = Color(0x4D1C398E);
  static const callGreen = Color(0xFF00D492);
  static const callGreenBg = Color(0x33004F3B);
  static const statusRedBg = Color(0x33FB2C36);
  static const statusGrayBar = Color(0xFF6A7282);
  static const statusGrayBg = Color(0x33364153);

  static const weeklyGradient = LinearGradient(
    begin: Alignment(-0.4, -1.0),
    end: Alignment(0.4, 1.0),
    colors: [blueGradientStart, cyan600],
  );

  static const fabGradient = LinearGradient(
    begin: Alignment(-0.6, -1.0),
    end: Alignment(0.6, 1.0),
    colors: [blue300, blue500, blue700],
    stops: [0.077, 0.458, 0.923],
  );

  static const proFabGradient = LinearGradient(
    begin: Alignment(-0.6, -1.0),
    end: Alignment(0.6, 1.0),
    colors: [Color(0xFFFBBF24), Color(0xFFF59E0B), Color(0xFFD97706)],
  );

  // Status colours (tokens.md §1). Dark uses the bright brand set; light the
  // darker AA-passing set. `warning` = no_show.
  static const darkStatusSuccess = Color(0xFF10B981);
  static const darkStatusWarning = Color(0xFFF59E0B);
  static const darkStatusError = Color(0xFFFF6467);

  static const lightStatusSuccess = Color(0xFF047857);
  static const lightStatusWarning = Color(0xFFB45309);
  static const lightStatusError = Color(0xFFB91C1C);

  // White-text fills for action buttons (tokens.md color.statusFill).
  static const statusFillSuccess = Color(0xFF047857);
  static const statusFillError = Color(0xFFDC2626);
}

extension AppColorsContext on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get screenBg =>
      isDark ? AppColors.darkScreenBg : AppColors.lightScreenBg;
  Color get surface => isDark ? AppColors.darkSurface : AppColors.lightSurface;
  Color get surfaceBorder =>
      isDark ? AppColors.darkSurfaceBorder : AppColors.lightSurfaceBorder;
  Color get buttonBg =>
      isDark ? AppColors.darkButtonBg : AppColors.lightButtonBg;
  Color get buttonBorder =>
      isDark ? AppColors.darkButtonBorder : AppColors.lightButtonBorder;
  Color get textPrimary =>
      isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
  Color get textSecondary =>
      isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
  Color get accentBlue => isDark ? AppColors.blue400 : AppColors.blue600;

  Color get statusSuccess =>
      isDark ? AppColors.darkStatusSuccess : AppColors.lightStatusSuccess;
  Color get statusWarning =>
      isDark ? AppColors.darkStatusWarning : AppColors.lightStatusWarning;
  Color get statusError =>
      isDark ? AppColors.darkStatusError : AppColors.lightStatusError;
}
