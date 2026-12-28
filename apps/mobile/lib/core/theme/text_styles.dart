import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTextStyles {
  AppTextStyles._();

  static TextStyle greeting() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
      );

  static TextStyle nameTitle() => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 28 / 18,
        letterSpacing: -0.4395,
      );

  static TextStyle sectionLabel() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle weeklyLabel() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle weeklyAmount() => GoogleFonts.inter(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 36 / 30,
        letterSpacing: 0.3955,
      );

  static TextStyle badgeText() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
      );

  static TextStyle statCaption() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
      );

  static TextStyle statValue() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle cardLabel() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
      );

  static TextStyle cardValue() => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 28 / 18,
        letterSpacing: -0.4395,
      );

  static TextStyle cardValueSuffix() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
      );

  static TextStyle appointmentName() => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 22.5 / 15,
        letterSpacing: -0.2344,
      );

  static TextStyle appointmentService() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle appointmentTime() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
      );

  static TextStyle navLabel() => GoogleFonts.inter(
        fontSize: 9,
        fontWeight: FontWeight.w600,
        height: 13.5 / 9,
        letterSpacing: 0.167,
      );

  static TextStyle emptyTitle() => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 24 / 16,
      );

  static TextStyle emptyHint() => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 18 / 13,
      );

  static TextStyle buttonLabel() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
      );

  // Calendar (UI-02)
  static TextStyle calendarMonth() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle calendarWeekday() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 16.5 / 11,
        letterSpacing: 0.0645,
      );

  static TextStyle calendarDay() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1,
        letterSpacing: -0.1504,
      );

  static TextStyle calendarToggle() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 16.5 / 11,
        letterSpacing: 0.0645,
      );

  static TextStyle summaryTitle() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle summaryMeta() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
      );

  static TextStyle pillBadge() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 16.5 / 11,
        letterSpacing: 0.0645,
      );

  /// The number of new bookings on a day (BOOK-04).
  static TextStyle microStrong() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 16 / 11,
      );

  static TextStyle pillBadgeRegular() => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w400,
        height: 16.5 / 11,
        letterSpacing: 0.0645,
      );

  static TextStyle priceLabel() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.1504,
      );

  static TextStyle tabLabel() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
      );

  // tokens.json font.style (UI-21 sign-in)
  static TextStyle wordmark({double size = 44}) =>
      GoogleFonts.bricolageGrotesque(
        fontSize: size,
        fontWeight: FontWeight.w800,
        height: 1,
        letterSpacing: -1,
      );

  static TextStyle titleXl() => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 32 / 24,
        letterSpacing: -0.5,
      );

  static TextStyle titleLg() => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 28 / 18,
        letterSpacing: -0.44,
      );

  /// A2 §6 button title 16/20.
  static TextStyle buttonTitle() => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 20 / 16,
      );

  static TextStyle labelLg() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 20 / 14,
        letterSpacing: -0.15,
      );

  static TextStyle titleSm() => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 22.5 / 15,
        letterSpacing: -0.23,
      );

  static TextStyle bodyMd() => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        letterSpacing: -0.15,
      );

  static TextStyle bodySm() => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 18 / 13,
      );

  static TextStyle labelSm() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 16 / 12,
      );

  static TextStyle caption() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
      );

  static TextStyle labelSmStrong() => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// Upper case for labels. Dart's toUpperCase is not locale-aware: in
/// Azerbaijani the dotted «i» must become «İ», not «I».
String upperFor(BuildContext context, String text) =>
    (Localizations.localeOf(context).languageCode == 'az'
            ? text.replaceAll('i', 'İ')
            : text)
        .toUpperCase();
