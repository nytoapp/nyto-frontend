import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'ds_mode.dart';

/// NYTO "District" design system (December 2026), based on the manager's
/// Gemini reference.
///
/// Warm alabaster canvas, charcoal ink, a coral → magenta → violet brand
/// gradient, and one vivid colour per category. Used by the main app
/// (Explore, Chats, Passes, Profile and everything under them). The
/// splash, welcome and onboarding screens keep the older `NytoColors` /
/// `NytoText` tokens until they are redesigned.
abstract final class DsColors {
  // Surfaces
  static Color get canvas => DsMode.isDark ? const Color(0xFF0B0B10) : const Color(0xFFFAF7F2); // alabaster
  static Color get cream => DsMode.isDark ? const Color(0xFF17171E) : const Color(0xFFF5EFE6);
  static Color get card => DsMode.isDark ? const Color(0xFF131319) : const Color(0xFFFFFFFF);
  static Color get border => DsMode.isDark ? const Color(0xFF25252E) : const Color(0xFFEAE4D8);
  static Color get borderStrong => DsMode.isDark ? const Color(0xFF34343F) : const Color(0xFFDCD3C3);

  // Ink
  static Color get ink => DsMode.isDark ? const Color(0xFFF5F2EC) : const Color(0xFF18181B); // charcoal
  static Color get ink2 => DsMode.isDark ? const Color(0xFFD6D2CA) : const Color(0xFF3F3F46);
  static Color get muted => DsMode.isDark ? const Color(0xFFA29E95) : const Color(0xFF6B6860);
  static Color get faint => DsMode.isDark ? const Color(0xFF6F6C66) : const Color(0xFF9A968C);

  // Accents
  static const terracotta = Color(0xFFE85D3F);
  static Color get terracottaSoft => DsMode.isDark ? const Color(0xFF2B1813) : const Color(0xFFFFF0EC);
  static const emerald = Color(0xFF10B981);

  /// Deep green for text on soft green; a bright green in dark mode.
  static Color get emeraldDeep => DsMode.isDark ? const Color(0xFF34D399) : const Color(0xFF0F4C3A);
  static Color get emeraldSoft => DsMode.isDark ? const Color(0xFF0F2721) : const Color(0xFFE6F7F1);
  static const violet = Color(0xFF6366F1);
  static Color get violetSoft => DsMode.isDark ? const Color(0xFF1C1D36) : const Color(0xFFEEF0FF);
  static const amber = Color(0xFFF59E0B);
  static Color get amberDeep => DsMode.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
  static Color get amberSoft => DsMode.isDark ? const Color(0xFF2A2111) : const Color(0xFFFEF6E6);
  static const magenta = Color(0xFFEC4899);
  static Color get magentaSoft => DsMode.isDark ? const Color(0xFF2B1322) : const Color(0xFFFDF0F7);
  static const cobalt = Color(0xFF0EA5E9);
  static Color get cobaltSoft => DsMode.isDark ? const Color(0xFF0E2331) : const Color(0xFFEBF7FE);
  static const danger = Color(0xFFDC2626);
  static Color get dangerSoft => DsMode.isDark ? const Color(0xFF2C1414) : const Color(0xFFFEF2F2);

  /// Text and icons on an ink-filled pill: white in light mode, charcoal in dark.
  static Color get onInk => DsMode.isDark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF);

  /// An always-dark panel for white text (toasts, the door check-in card):
  /// charcoal in light mode, a lifted graphite in dark mode so it still
  /// stands off the canvas.
  static Color get panel => DsMode.isDark ? const Color(0xFF262630) : const Color(0xFF18181B);

  /// Warm gold used for dates written over photos.
  static const dateGold = Color(0xFFFCD34D);
}

abstract final class DsGradients {
  /// The signature brand gradient: the primary button and the active tab.
  static const brand = LinearGradient(colors: [DsColors.terracotta, DsColors.magenta]);

  /// Three-stop gradient for the most expressive moments ("Host a plan").
  static const brandWide = LinearGradient(colors: [DsColors.terracotta, DsColors.magenta, DsColors.violet]);

  /// Clubs and organizer surfaces.
  static const club = LinearGradient(colors: [DsColors.violet, DsColors.magenta]);

  /// The pass strip in group chats.
  static const pass = LinearGradient(colors: [Color(0xFF0F4C3A), DsColors.emerald]);

  /// Legibility scrim over photography (cards). Eased rather than linear, so
  /// the darkening starts where the text block starts and the photo above
  /// stays bright: text reads on any photo, light skies included.
  static const photo = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x1F000000), Color(0x14000000), Color(0x40000000), Color(0x99000000), Color(0xE0000000)],
    stops: [0.0, 0.3, 0.5, 0.72, 1.0],
  );

  /// Full-bleed photo headers: also shades the top so the status bar and the
  /// round back/share buttons stay readable.
  static const photoHeader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x66000000), Color(0x0D000000), Color(0x33000000), Color(0x99000000), Color(0xE6000000)],
    stops: [0.0, 0.25, 0.45, 0.68, 1.0],
  );

  static RadialGradient get canvasGlow => RadialGradient(
    center: Alignment.topLeft,
    radius: 1.4,
    colors: [DsMode.isDark ? const Color(0xFF121218) : const Color(0xFFFBF8F3), DsColors.canvas],
  );
}

abstract final class DsRadius {
  static const double xs = 10;
  static const double sm = 14;
  static const double md = 18; // tiles, inputs
  static const double lg = 24; // cards
  static const double sheet = 30;
  static const double pill = 999;
}

abstract final class DsSpace {
  static const double gutter = 20;
  static const double section = 28;
}

abstract final class DsShadow {
  static const xs = [BoxShadow(color: Color(0x0D18181B), blurRadius: 3, offset: Offset(0, 1))];
  static const card = [
    BoxShadow(color: Color(0x1418181B), blurRadius: 24, spreadRadius: -10, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x0A18181B), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const lift = [BoxShadow(color: Color(0x2418181B), blurRadius: 32, spreadRadius: -12, offset: Offset(0, 18))];
  static List<BoxShadow> glow(Color c) => [
    BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 28, spreadRadius: -6, offset: Offset(0, 12)),
  ];
}

/// Type scale. Fraunces (serif) for titles, prices and numbers; Plus
/// Jakarta Sans for everything else. Sizes run about 1–2 pt larger than
/// the web reference so text reads comfortably on a real phone (12 pt
/// minimum), and they scale with the system text size.
abstract final class DsText {
  static const _serif = 'Fraunces';
  static const _sans = 'PlusJakartaSans';

  static TextStyle _f(double size, double weight, {double height = 1.1, double ls = -0.3}) => TextStyle(
    fontFamily: _serif,
    fontSize: size,
    height: height,
    letterSpacing: ls,
    color: DsColors.ink,
    fontWeight: _w(weight),
    fontVariations: [FontVariation('wght', weight), FontVariation('opsz', size.clamp(9, 144).toDouble()), FontVariation('SOFT', 30)],
  );

  static TextStyle _s(double size, double weight, {double height = 1.35, double ls = -0.1, Color? color}) => TextStyle(
    fontFamily: _sans,
    fontSize: size,
    height: height,
    letterSpacing: ls,
    color: color ?? DsColors.ink,
    fontWeight: _w(weight),
    fontVariations: [FontVariation('wght', weight)],
  );

  static FontWeight _w(double w) => FontWeight.values[((w / 100).round() - 1).clamp(0, 8)];

  // Serif
  static TextStyle get hero => _f(34, 700, height: 1.04, ls: -0.9); // "What's alive near you"
  static TextStyle get title1 => _f(30, 700, height: 1.08, ls: -0.7);
  static TextStyle get title2 => _f(24, 700, height: 1.12, ls: -0.5);
  static TextStyle get title3 => _f(20, 700, height: 1.18, ls: -0.3); // section titles
  static TextStyle get title4 => _f(17, 650, height: 1.22, ls: -0.2);
  static TextStyle get figure => _f(26, 700, height: 1, ls: -0.5);
  static TextStyle get quote => _f(18, 500, height: 1.35, ls: -0.2);

  // Sans
  static TextStyle get headline => _s(16, 800, height: 1.28, ls: -0.3); // card titles
  static TextStyle get bodyStrong => _s(15, 700, height: 1.4, ls: -0.2);
  static TextStyle get body => _s(15, 500, height: 1.5, ls: -0.1, color: DsColors.ink2);
  static TextStyle get callout => _s(14, 500, height: 1.45, color: DsColors.muted);
  static TextStyle get label => _s(14, 700, height: 1.2, ls: -0.15);
  static TextStyle get labelSm => _s(13, 700, height: 1.2, ls: -0.1);
  static TextStyle get caption => _s(13, 500, height: 1.35, color: DsColors.muted);
  static TextStyle get micro => _s(12, 700, height: 1.2, ls: 0);
  static TextStyle get button => _s(15, 800, height: 1.2, ls: -0.2);
  static TextStyle get price => _s(17, 800, height: 1.1, ls: -0.4);

  /// Capitalised, widely spaced label above a serif title ("GO OUT TODAY · INSTANT").
  static TextStyle get eyebrow => _s(12, 800, height: 1.2, ls: 1.5);
}

extension DsTextX on TextStyle {
  TextStyle c(Color color) => copyWith(color: color);
}

/// Category identity: colour, soft tint, icon and gradient, as in the reference.
enum DsCategory {
  all('All', LucideIcons.flame, Color(0xFF3F3F46)),
  dining('Dining', LucideIcons.utensils, Color(0xFFF97316)),
  sports('Sports', LucideIcons.trophy, Color(0xFF059669)),
  movies('Movies', LucideIcons.clapperboard, Color(0xFF8B5CF6)),
  art('Art', LucideIcons.palette, Color(0xFF0891B2)),
  games('Board Games', LucideIcons.dices, Color(0xFFEA580C)),
  music('Music & Live', LucideIcons.music, Color(0xFFF43F5E)),
  work('Work & Tech', LucideIcons.sparkles, Color(0xFF2563EB));

  const DsCategory(this.label, this.icon, this._gradientEnd);

  final String label;
  final IconData icon;
  final Color _gradientEnd;

  /// Solid fill for active pills and badges.
  Color get color => switch (this) {
    all => DsColors.ink,
    dining => DsColors.terracotta,
    sports => DsColors.emerald,
    movies => DsColors.violet,
    art => const Color(0xFF0891B2),
    games => DsColors.amber,
    music => DsColors.magenta,
    work => DsColors.cobalt,
  };

  /// Tint behind the icon and on info strips (deep in dark mode).
  Color get soft => switch (this) {
    all => DsColors.cream,
    dining => DsColors.terracottaSoft,
    sports => DsColors.emeraldSoft,
    movies => DsColors.violetSoft,
    art => DsMode.isDark ? const Color(0xFF0B2A33) : const Color(0xFFE6F6FA),
    games => DsColors.amberSoft,
    music => DsColors.magentaSoft,
    work => DsColors.cobaltSoft,
  };

  /// Readable text colour on [soft].
  Color get text => switch (this) {
    all => DsColors.ink,
    sports => DsMode.isDark ? DsColors.emerald : DsColors.emeraldDeep,
    games => DsMode.isDark ? DsColors.amber : DsColors.amberDeep,
    _ => color,
  };

  /// Text and icons on [color] (the active pill).
  Color get onColor => this == all ? DsColors.onInk : Colors.white;

  List<Color> get gradientColors => this == all ? const [Color(0xFF18181B), Color(0xFF3F3F46)] : [color, _gradientEnd];

  LinearGradient get gradient => LinearGradient(colors: gradientColors);

  /// Maps a free-text backend category ("dining", "Food & drink", "sports").
  static DsCategory parse(String? raw) {
    final s = (raw ?? '').toLowerCase();
    if (s.isEmpty) return DsCategory.dining;
    if (s.contains('din') || s.contains('food') || s.contains('supper') || s.contains('table')) {
      return DsCategory.dining;
    }
    if (s.contains('sport') || s.contains('fit') || s.contains('run') || s.contains('match')) {
      return DsCategory.sports;
    }
    if (s.contains('movie') || s.contains('film') || s.contains('cinema')) return DsCategory.movies;
    if (s == 'art' || s.contains('paint') || s.contains('pottery') || s.contains('gallery')) return DsCategory.art;
    if (s.contains('game') || s.contains('board')) return DsCategory.games;
    if (s.contains('music') || s.contains('live') || s.contains('gig')) return DsCategory.music;
    if (s.contains('work') || s.contains('tech') || s.contains('founder')) return DsCategory.work;
    return DsCategory.dining;
  }
}

/// Theme for the main app shell, so Material widgets (sheets, inputs,
/// snack bars, switches) match the new system without per-widget styling.
abstract final class DsTheme {
  static ThemeData of(ThemeData base) {
    final sans = DsText.body.fontFamily;
    return base.copyWith(
      scaffoldBackgroundColor: DsColors.canvas,
      canvasColor: DsColors.canvas,
      colorScheme: base.colorScheme.copyWith(
        primary: DsColors.ink,
        secondary: DsColors.terracotta,
        surface: DsColors.card,
        onSurface: DsColors.ink,
        outline: DsColors.border,
        error: DsColors.danger,
      ),
      // Every Material text style needs a colour: some Flutter widgets
      // (e.g. FlexibleSpaceBar) assert on it instead of falling back.
      textTheme: base.textTheme.apply(fontFamily: sans, bodyColor: DsColors.ink, displayColor: DsColors.ink),
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: sans, bodyColor: Colors.white, displayColor: Colors.white),
      dividerColor: DsColors.border,
      dividerTheme: DividerThemeData(color: DsColors.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: DsColors.ink, size: 20),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: DsColors.terracotta,
        selectionColor: DsColors.terracotta.withValues(alpha: 0.22),
        selectionHandleColor: DsColors.terracotta,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: DsColors.terracotta, linearTrackColor: DsColors.cream),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DsColors.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: DsText.body.c(DsColors.faint),
        border: _border(DsColors.border),
        enabledBorder: _border(DsColors.border),
        focusedBorder: _border(DsColors.terracotta, 1.5),
        errorBorder: _border(DsColors.danger),
        focusedErrorBorder: _border(DsColors.danger, 1.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? DsColors.emerald : DsColors.borderStrong),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: DsColors.canvas,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Color(0x8018181B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(DsRadius.sheet))),
      ),
      datePickerTheme: _datePicker(sans),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: DsColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DsRadius.lg)),
        dialHandColor: DsColors.terracotta,
        dialBackgroundColor: DsColors.cream,
        hourMinuteColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? DsColors.terracottaSoft : DsColors.cream),
        hourMinuteTextColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? DsColors.terracotta : DsColors.ink),
        dayPeriodColor: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? DsColors.terracottaSoft : Colors.transparent,
        ),
        dayPeriodTextColor: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? DsColors.terracotta : DsColors.muted),
        dayPeriodBorderSide: BorderSide(color: DsColors.border),
        helpTextStyle: DsText.labelSm.c(DsColors.muted),
        // Same as the date picker: a quiet Cancel, the brand colour only on OK.
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: DsColors.muted, textStyle: DsText.button),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: DsColors.terracotta, textStyle: DsText.button),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: DsColors.panel,
        contentTextStyle: TextStyle(fontFamily: sans, color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
      ),
    );
  }

  /// Calendars in NYTO colours. Each state is explicit so nothing ends up
  /// coral-on-coral: a selected day is always white on terracotta (today
  /// included), today on its own is terracotta, and days outside the allowed
  /// range are greyed out so they never look tappable.
  static DatePickerThemeData _datePicker(String? sans) {
    Color? fg(Set<WidgetState> s, {required Color idle}) {
      if (s.contains(WidgetState.disabled)) return DsColors.faint.withValues(alpha: 0.55);
      if (s.contains(WidgetState.selected)) return Colors.white;
      return idle;
    }

    Color? bg(Set<WidgetState> s, Color selected) => s.contains(WidgetState.selected) ? selected : null;

    return DatePickerThemeData(
      backgroundColor: DsColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DsRadius.lg)),
      headerBackgroundColor: DsColors.cream,
      headerForegroundColor: DsColors.ink,
      headerHeadlineStyle: TextStyle(fontFamily: 'Fraunces', fontSize: 30, fontWeight: FontWeight.w700, color: DsColors.ink),
      headerHelpStyle: DsText.labelSm.c(DsColors.muted),
      weekdayStyle: TextStyle(fontFamily: sans, fontSize: 13, fontWeight: FontWeight.w700, color: DsColors.muted),
      dayStyle: TextStyle(fontFamily: sans, fontSize: 15, fontWeight: FontWeight.w600),
      dayForegroundColor: WidgetStateProperty.resolveWith((s) => fg(s, idle: DsColors.ink)),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) => bg(s, DsColors.terracotta)),
      todayForegroundColor: WidgetStateProperty.resolveWith((s) => fg(s, idle: DsColors.terracotta)),
      todayBackgroundColor: WidgetStateProperty.resolveWith((s) => bg(s, DsColors.terracotta)),
      todayBorder: const BorderSide(color: DsColors.terracotta, width: 1.2),
      yearForegroundColor: WidgetStateProperty.resolveWith((s) => fg(s, idle: DsColors.ink)),
      yearBackgroundColor: WidgetStateProperty.resolveWith((s) => bg(s, DsColors.ink)),
      dividerColor: DsColors.border,
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: DsColors.muted, textStyle: DsText.button),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: DsColors.terracotta, textStyle: DsText.button),
    );
  }

  static OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(DsRadius.md),
    borderSide: BorderSide(color: c, width: w),
  );
}

/// System bar styles. Flutter's SystemUiOverlayStyle.dark/.light presets also
/// paint the Android navigation bar black with white buttons, which wash out
/// over our cream screens. Every NYTO screen ends on a light surface, so the
/// navigation bar stays transparent with dark buttons; only the status bar
/// changes with what sits under it.
abstract final class DsSystemUi {
  /// The screen's own canvas under the status bar: dark icons in light mode,
  /// light icons in dark mode.
  static SystemUiOverlayStyle get onLight => DsMode.isDark ? _canvasDark : _canvasLight;

  /// A photo or dark header under the status bar: light status icons.
  static SystemUiOverlayStyle get onPhoto => DsMode.isDark ? _photoDark : _photoLight;

  static const _canvasDark = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  static const _photoDark = _canvasDark;

  static const _canvasLight = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  static const _photoLight = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}
