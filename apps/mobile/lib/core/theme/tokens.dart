import 'package:flutter/material.dart';

// shortcut: hand-copied from packages/design-tokens/tokens.json (v1) — only the
// tokens the screens use so far; replace with output/tokens.dart once the
// generator exists (docs/design/tokens.md §3).

/// Semantic colours of the current theme: `context.tokens.textPrimary`.
class AppTokens {
  const AppTokens._({
    required this.bgScreen,
    required this.bgSurface,
    required this.bgSurfaceRaised,
    required this.bgAccentSubtle,
    required this.borderDefault,
    required this.borderStrong,
    required this.borderFocus,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textOnAccent,
    required this.textAccent,
    required this.accentFill,
    required this.statusSuccess,
    required this.statusSuccessSubtle,
    required this.statusError,
    required this.statusErrorSubtle,
    required this.statusWarning,
    required this.statusWarningSubtle,
    required this.statusInfoSubtle,
    required this.shadowCardRaised,
  });

  final Color bgScreen;
  final Color bgSurface;
  final Color bgSurfaceRaised;
  final Color bgAccentSubtle;
  final Color borderDefault;
  final Color borderStrong;
  final Color borderFocus;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textOnAccent;
  final Color textAccent;
  final Color accentFill;
  final Color statusSuccess;
  final Color statusSuccessSubtle;
  final Color statusError;
  final Color statusErrorSubtle;
  final Color statusWarning;
  final Color statusWarningSubtle;
  final Color statusInfoSubtle;

  /// tokens.json `shadow.cardRaised` (dark / light).
  final List<BoxShadow> shadowCardRaised;

  static const dark = AppTokens._(
    bgScreen: Color(0xFF030712),
    bgSurface: Color(0xFF101828),
    bgSurfaceRaised: Color(0xFF1E2939),
    bgAccentSubtle: Color(0x4D1C398E),
    borderDefault: Color(0xFF1E2939),
    borderStrong: Color(0xFF364153),
    borderFocus: Color(0xFF3B82F6),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFF99A1AF),
    textTertiary: Color(0xFF6A7282),
    textOnAccent: Color(0xFFFFFFFF),
    textAccent: Color(0xFF51A2FF),
    accentFill: Color(0xFF1A56DB),
    statusSuccess: Color(0xFF10B981),
    statusSuccessSubtle: Color(0x33004F3B),
    statusError: Color(0xFFFF6467),
    statusErrorSubtle: Color(0x33FB2C36),
    statusWarning: Color(0xFFF59E0B),
    statusWarningSubtle: Color(0x26F59E0B),
    statusInfoSubtle: Color(0x331C398E),
    shadowCardRaised: [
      BoxShadow(color: Color(0x4D000000), offset: Offset(0, 2), blurRadius: 12),
    ],
  );

  static const light = AppTokens._(
    bgScreen: Color(0xFFFFFFFF),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceRaised: Color(0xFFF3F4F6),
    bgAccentSubtle: Color(0xFFDBEAFE),
    borderDefault: Color(0xFFE5E7EB),
    borderStrong: Color(0xFFD1D5DB),
    borderFocus: Color(0xFF1A56DB),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF6B7280),
    textTertiary: Color(0xFF9CA3AF),
    textOnAccent: Color(0xFFFFFFFF),
    textAccent: Color(0xFF1A56DB),
    accentFill: Color(0xFF1A56DB),
    statusSuccess: Color(0xFF047857),
    statusSuccessSubtle: Color(0xFFD1FAE5),
    statusError: Color(0xFFB91C1C),
    statusErrorSubtle: Color(0xFFFEE2E2),
    statusWarning: Color(0xFFB45309),
    statusWarningSubtle: Color(0xFFFEF3C7),
    statusInfoSubtle: Color(0xFFDBEAFE),
    shadowCardRaised: [
      BoxShadow(color: Color(0x1A111827), offset: Offset(0, 4), blurRadius: 12),
    ],
  );
}

/// tokens.json `color.statusFill`: solid fills with white text, same in both
/// themes (e.g. a destructive «Sil» button).
abstract final class AppStatusFill {
  static const success = Color(0xFF047857);
  static const error = Color(0xFFDC2626);
  static const onFill = Color(0xFFFFFFFF);
}

/// tokens.json `spacing`, `radius`, `size`.
abstract final class AppSpace {
  static const s1 = 4.0;
  static const s1_5 = 6.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const screenX = 20.0;
}

abstract final class AppRadius {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const full = 999.0;
}

/// tokens.json `gradient.brand` (135°).
abstract final class AppGradient {
  static const brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1A56DB), Color(0xFF3B82F6)],
  );
}

abstract final class AppSize {
  static const touchTargetMin = 44.0;
  static const buttonHeight = 56.0;
  static const iconSm = 16.0;
  static const iconMd = 20.0;
  static const borderWidth = 1.0;
  static const focusRingWidth = 2.0;
}

extension AppTokensContext on BuildContext {
  AppTokens get tokens => Theme.of(this).brightness == Brightness.dark
      ? AppTokens.dark
      : AppTokens.light;
}
