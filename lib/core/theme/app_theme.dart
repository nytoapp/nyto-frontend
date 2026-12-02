import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// NYTO Editorial Light design system.
/// Inspired by Airbnb, Zomato, Swiggy Dineout, Hinge, and Luma —
/// crisp alabaster canvas, pure white elevated cards, rich obsidian ink,
/// and warm Coral-Rose hospitality accents.
class NytoColors {
  // ── Surfaces (Crisp Alabaster & Pure White) ─────────────────────────────
  static const Color ground = Color(0xFFF7F7F8);
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFF1F1F4);
  static const Color surfaceHighlight = Color(0xFFE6E6EC);
  static const Color border = Color(0xFFE8E8EE);
  static const Color borderStrong = Color(0xFFD2D2DC);

  // ── Primary Interactive & Brand Accents ─────────────────────────────────
  /// Rich Obsidian Ink — primary CTA button fill (paired with [onPrimaryCta]).
  static const Color primaryCta = Color(0xFF111111);
  static const Color onPrimaryCta = Color(0xFFFFFFFF);

  /// Kept alias for primary CTA surfaces.
  static const Color champagne = primaryCta;
  static const Color champagnePressed = Color(0xFF27272A);

  /// Signature Coral-Rose — warm social hospitality accent (Airbnb × Zomato).
  static const Color cta = Color(0xFFFF385C);
  static const Color ctaDeep = Color(0xFFE31C5F);
  static const Color ctaSoft = Color(0xFFFF5A79);
  static const Color ctaTint = Color(0xFFFFF0F3);
  static const Color ctaDisabled = Color(0x52FF385C);

  /// Warm Amber-Gold — streaks, curated tags, VIP/host highlights.
  static const Color gold = Color(0xFFD97706);
  static const Color goldSoft = Color(0xFFFEF3C7);

  // ── Typography (Obsidian Ink & Cool Slate) ──────────────────────────────
  static const Color headline = Color(0xFF111111);
  static const Color subtext = Color(0xFF5A5A64);
  static const Color muted = Color(0xFF8E8E98);

  // ── App shell aliases (existing call sites) ─────────────────────────────
  static const Color bg = ground;
  static const Color surface = surfaceElevated;
  static const Color cream = headline;
  static const Color creamMuted = subtext;
  static const Color creamFaint = Color(0x1A111111);
  static const Color pureBlack = Color(0xFF111111);
  static const Color brandInk = ground;

  /// Brand gradient stops (deep rose → coral → blush).
  static const Color brandViolet = ctaDeep;
  static const Color brandMagenta = cta;
  static const Color brandPink = Color(0xFFFF6B8A);

  static const Color glass = Color(0xCCFFFFFF);
  static const Color glassStrong = Color(0xF2FFFFFF);

  // ── Semantic ────────────────────────────────────────────────────────────
  static const Color orange = Color(0xFFEA580C);
  static const Color orangeDisabled = Color(0x59EA580C);
  static const Color moss = Color(0xFF0F8A5F);
  static const Color mossSoft = Color(0xFFE6F7F0);
  static const Color danger = Color(0xFFDC2626);
}

class AppTheme {
  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: NytoColors.ground,
      canvasColor: NytoColors.ground,
      colorScheme: const ColorScheme.light(
        primary: NytoColors.cta,
        onPrimary: Colors.white,
        secondary: NytoColors.primaryCta,
        onSecondary: Colors.white,
        surface: NytoColors.surfaceElevated,
        onSurface: NytoColors.headline,
        outline: NytoColors.border,
        error: NytoColors.danger,
        onError: Colors.white,
      ),
    );

    return base.copyWith(
      dividerColor: NytoColors.border,
      splashColor: NytoColors.cta.withValues(alpha: 0.08),
      highlightColor: NytoColors.cta.withValues(alpha: 0.04),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: NytoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: NytoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: NytoColors.border),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: NytoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: NytoColors.surfaceSoft,
        headerForegroundColor: NytoColors.headline,
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return NytoColors.headline;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NytoColors.primaryCta;
          }
          return null;
        }),
        todayBorder: const BorderSide(color: NytoColors.cta),
        todayForegroundColor: const WidgetStatePropertyAll(NytoColors.cta),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: NytoColors.primaryCta,
        contentTextStyle: GoogleFonts.dmSans(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: TextTheme(
        displayLarge: GoogleFonts.dmSerifDisplay(
          fontSize: 34,
          fontWeight: FontWeight.w400,
          color: NytoColors.headline,
          height: 1.12,
          letterSpacing: -0.4,
        ),
        headlineMedium: GoogleFonts.dmSerifDisplay(
          fontSize: 26,
          fontWeight: FontWeight.w400,
          color: NytoColors.headline,
          height: 1.2,
          letterSpacing: -0.2,
        ),
        titleMedium: GoogleFonts.dmSans(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: NytoColors.headline,
        ),
        bodyLarge: GoogleFonts.dmSans(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: NytoColors.headline,
          height: 1.45,
        ),
        bodyMedium: GoogleFonts.dmSans(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: NytoColors.subtext,
          height: 1.5,
        ),
        labelSmall: GoogleFonts.dmSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
          color: NytoColors.muted,
        ),
      ),
    );
  }

  /// Alias for light theme.
  static ThemeData get light => dark;
}
