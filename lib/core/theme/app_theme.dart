import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// NYTO colour tokens — "Linen & Forest" (chosen 2026-12-03, replaces the
/// cool paper + #0E7A5F green of master prompt 7.2).
///
/// Warm linen canvas + warm ink buttons + ONE deep forest-green accent. Light mode
/// only; dark is reserved for cinematic media, hero cards and the entry
/// ticket. The flame orange is used by the streak flame and nothing else.
///
/// Type, spacing, radii and shadows live in `nyto_tokens.dart`; components
/// live in `core/widgets/nyto_ui.dart`.
class NytoColors {
  // ── Surfaces (Crisp Alabaster & Pure White) ─────────────────────────────
  static const Color ground = Color(0xFFF4F0E8);
  static const Color surfaceElevated = Color(0xFFFFFDF9);
  static const Color surfaceSoft = Color(0xFFECE6DA);
  static const Color surfaceHighlight = Color(0xFFE3DCCD);
  static const Color border = Color(0xFFE6DFD2);
  static const Color borderStrong = Color(0xFFD4CBBA);

  // ── Primary Interactive & Brand Accents ─────────────────────────────────
  /// Rich Obsidian Ink — primary CTA button fill (paired with [onPrimaryCta]).
  static const Color primaryCta = Color(0xFF1C1A16);
  static const Color onPrimaryCta = Color(0xFFFFFDF9);

  /// Kept alias for primary CTA surfaces.
  static const Color champagne = primaryCta;
  static const Color champagnePressed = Color(0xFF2E2A24);

  /// Signature deep green — Spotify / Timeleft style single accent.
  static const Color cta = Color(0xFF2F5D45);
  static const Color ctaDeep = Color(0xFF244A37);
  static const Color ctaSoft = Color(0xFF3E7558);
  static const Color ctaTint = Color(0xFFE1E8DC);
  static const Color ctaDisabled = Color(0x522F5D45);

  /// Kept for streaks / highlights — same green family, one-accent rule.
  static const Color gold = Color(0xFF2F5D45);
  static const Color goldSoft = Color(0xFFE1E8DC);

  // ── Typography (Obsidian Ink & Cool Slate) ──────────────────────────────
  static const Color headline = Color(0xFF1C1A16);
  static const Color subtext = Color(0xFF625C51);
  static const Color muted = Color(0xFF7A7365);

  // ── App shell aliases (existing call sites) ─────────────────────────────
  static const Color bg = ground;
  static const Color surface = surfaceElevated;
  static const Color cream = headline;
  static const Color creamMuted = subtext;
  static const Color creamFaint = Color(0x1A1C1A16);
  static const Color pureBlack = Color(0xFF1C1A16);
  static const Color brandInk = ground;

  /// Brand gradient stops (deep rose → coral → blush).
  static const Color brandViolet = ctaDeep;
  static const Color brandMagenta = cta;
  static const Color brandPink = Color(0xFF3E7558);

  static const Color glass = Color(0xCCFFFDF9);
  static const Color glassStrong = Color(0xF2FFFDF9);

  // ── Semantic ────────────────────────────────────────────────────────────
  static const Color orange = Color(0xFFEA580C);
  static const Color orangeDisabled = Color(0x59EA580C);
  static const Color moss = Color(0xFF2F5D45);
  static const Color mossSoft = Color(0xFFE1E8DC);
  static const Color danger = Color(0xFFC0392B);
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
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      dividerColor: NytoColors.border,
      dividerTheme: const DividerThemeData(
        color: NytoColors.border,
        thickness: 1,
        space: 1,
      ),
      splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      splashColor: NytoColors.headline.withValues(alpha: 0.05),
      highlightColor: NytoColors.headline.withValues(alpha: 0.03),
      iconTheme: const IconThemeData(color: NytoColors.headline, size: 22),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: NytoColors.cta,
        selectionColor: NytoColors.cta.withValues(alpha: 0.22),
        selectionHandleColor: NytoColors.cta,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: NytoColors.cta,
        linearTrackColor: NytoColors.surfaceHighlight,
        circularTrackColor: Colors.transparent,
      ),
      // Inputs: white fill, hairline, 16 radius, green focus. Never dark.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NytoColors.surfaceElevated,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: GoogleFonts.dmSans(
          fontSize: 15,
          color: NytoColors.muted,
        ),
        labelStyle: GoogleFonts.dmSans(
          fontSize: 15,
          color: NytoColors.subtext,
        ),
        floatingLabelStyle: GoogleFonts.dmSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: NytoColors.cta,
        ),
        helperStyle: GoogleFonts.dmSans(fontSize: 12, color: NytoColors.muted),
        errorStyle: GoogleFonts.dmSans(fontSize: 12, color: NytoColors.danger),
        prefixIconColor: NytoColors.muted,
        suffixIconColor: NytoColors.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.cta, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.danger, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: NytoColors.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: NytoColors.primaryCta,
          foregroundColor: Colors.white,
          disabledBackgroundColor: NytoColors.surfaceHighlight,
          disabledForegroundColor: NytoColors.muted,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.dmSans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: NytoColors.primaryCta,
          foregroundColor: Colors.white,
          disabledBackgroundColor: NytoColors.surfaceHighlight,
          disabledForegroundColor: NytoColors.muted,
          elevation: 0,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.dmSans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NytoColors.headline,
          backgroundColor: NytoColors.surfaceElevated,
          side: const BorderSide(color: NytoColors.borderStrong),
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.dmSans(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: NytoColors.cta,
          minimumSize: const Size(44, 44),
          textStyle: GoogleFonts.dmSans(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return NytoColors.cta;
          return NytoColors.surfaceHighlight;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return NytoColors.cta;
          return Colors.transparent;
        }),
        side: const BorderSide(color: NytoColors.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return NytoColors.cta;
          return NytoColors.borderStrong;
        }),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: NytoColors.primaryCta,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: GoogleFonts.dmSans(fontSize: 12, color: Colors.white),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: NytoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: NytoColors.borderStrong,
        dragHandleSize: Size(36, 4),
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

