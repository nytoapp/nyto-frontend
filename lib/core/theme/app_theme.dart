import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Legacy NYTO colour names, mapped onto the District design system palette
/// (lib/core/theme/ds_tokens.dart) so screens not yet rebuilt on DsColors
/// still match the redesign: alabaster canvas, charcoal ink, coral accent.
/// New code should use DsColors / DsText directly.
class NytoColors {
  // ── Surfaces (Crisp Alabaster & Pure White) ─────────────────────────────
  static const Color ground = Color(0xFFFAF7F2);
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFF5EFE6);
  static const Color surfaceHighlight = Color(0xFFEFE8DC);
  static const Color border = Color(0xFFEAE4D8);
  static const Color borderStrong = Color(0xFFD9D1C2);

  // ── Primary Interactive & Brand Accents ─────────────────────────────────
  /// Rich Obsidian Ink — primary CTA button fill (paired with [onPrimaryCta]).
  static const Color primaryCta = Color(0xFF18181B);
  static const Color onPrimaryCta = Color(0xFFFFFDF9);

  /// Kept alias for primary CTA surfaces.
  static const Color champagne = primaryCta;
  static const Color champagnePressed = Color(0xFF2C2C30);

  /// The single accent: NYTO coral (DsColors.terracotta).
  static const Color cta = Color(0xFFE85D3F);
  static const Color ctaDeep = Color(0xFFC94A2F);
  static const Color ctaSoft = Color(0xFFF07A5F);
  static const Color ctaTint = Color(0xFFFFF0EC);
  static const Color ctaDisabled = Color(0x52E85D3F);

  /// Kept for streaks / highlights — same accent.
  static const Color gold = Color(0xFFE85D3F);
  static const Color goldSoft = Color(0xFFFFF0EC);

  // ── Typography (Obsidian Ink & Cool Slate) ──────────────────────────────
  static const Color headline = Color(0xFF18181B);
  static const Color subtext = Color(0xFF57534E);
  static const Color muted = Color(0xFF6B6860);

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
  static const Color brandPink = Color(0xFFF07A5F);

  static const Color glass = Color(0xCCFFFDF9);
  static const Color glassStrong = Color(0xF2FFFDF9);

  // ── Semantic ────────────────────────────────────────────────────────────
  static const Color orange = Color(0xFFEA580C);
  static const Color orangeDisabled = Color(0x59EA580C);
  static const Color moss = Color(0xFF059669);
  static const Color mossSoft = Color(0xFFE6F7F1);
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
      dividerTheme: const DividerThemeData(color: NytoColors.border, thickness: 1, space: 1),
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, color: NytoColors.muted),
        labelStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, color: NytoColors.subtext),
        floatingLabelStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 14, fontWeight: FontWeight.w600, color: NytoColors.cta),
        helperStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, color: NytoColors.muted),
        errorStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, color: NytoColors.danger),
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
          textStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 16, fontWeight: FontWeight.w600),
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
          textStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NytoColors.headline,
          backgroundColor: NytoColors.surfaceElevated,
          side: const BorderSide(color: NytoColors.borderStrong),
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: NytoColors.cta,
          minimumSize: const Size(44, 44),
          textStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, fontWeight: FontWeight.w600),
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
        decoration: BoxDecoration(color: NytoColors.primaryCta, borderRadius: BorderRadius.circular(10)),
        textStyle: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, color: Colors.white),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: NytoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: NytoColors.borderStrong,
        dragHandleSize: Size(36, 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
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
        contentTextStyle: TextStyle(fontFamily: 'PlusJakartaSans', color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontFamily: 'Fraunces',
          fontWeight: FontWeight.w700,
          fontSize: 34,

          color: NytoColors.headline,
          height: 1.12,
          letterSpacing: -0.4,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'Fraunces',
          fontWeight: FontWeight.w700,
          fontSize: 26,

          color: NytoColors.headline,
          height: 1.2,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 15, fontWeight: FontWeight.w600, color: NytoColors.headline),
        bodyLarge: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: NytoColors.headline,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: NytoColors.subtext,
          height: 1.5,
        ),
        labelSmall: TextStyle(
          fontFamily: 'PlusJakartaSans',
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
