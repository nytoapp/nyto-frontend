import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';

/// Spacing scale — 4/8/12/16/20/24/32. Use these, never ad-hoc numbers.
abstract final class NytoSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal padding of every full-width screen.
  static const double gutter = 20;

  /// Gap between major sections of a screen.
  static const double section = 32;
}

/// Corner radii. Buttons and chips are always full pills.
abstract final class NytoRadius {
  static const double sm = 12;
  static const double input = 16;
  static const double card = 20;
  static const double hero = 24;
  static const double sheet = 28;
  static const double pill = 999;
}

/// Elevation is a hairline plus one very soft shadow — never heavy.
abstract final class NytoShadow {
  /// `0 8px 24px -12px rgba(15,23,42,.14)` from the spec.
  static const card = [
    BoxShadow(
      color: Color(0x2E3A2E1C),
      blurRadius: 24,
      spreadRadius: -12,
      offset: Offset(0, 8),
    ),
  ];

  /// Floating chrome (bottom nav, sticky footers).
  static const float = [
    BoxShadow(
      color: Color(0x293A2E1C),
      blurRadius: 32,
      spreadRadius: -10,
      offset: Offset(0, 12),
    ),
  ];

  /// Dark hero cards and tickets sitting on the paper ground.
  static const hero = [
    BoxShadow(
      color: Color(0x3317211B),
      blurRadius: 32,
      spreadRadius: -14,
      offset: Offset(0, 16),
    ),
  ];
}

/// Brand gradients — the only dark surfaces allowed on light screens.
abstract final class NytoGradients {
  /// Featured hero cards, meetup hero fade.
  static const cinematic = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1B2A21), Color(0xFF22382B), Color(0xFF2F5D45)],
  );

  /// Venue-entry ticket and meetup pass.
  static const ticket = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF22382B), Color(0xFF17211B)],
  );

  /// My chat bubble.
  static const bubble = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [NytoColors.ctaSoft, NytoColors.ctaDeep],
  );

  /// Legibility scrim over photography (transparent → green-black).
  static const photoScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x0017211B), Color(0x6617211B), Color(0xE617211B)],
    stops: [0.35, 0.65, 1.0],
  );
}

/// Type scale. Serif for titles, numbers and prices; sans for everything a
/// person reads or taps; mono for codes and countdowns.
///
/// Every style defaults to ink. Pass a colour with `.copyWith(color: …)` or
/// use the `.on(color)` helper below.
abstract final class NytoText {
  // ── Serif (DM Serif Display) ───────────────────────────────────────────
  static TextStyle get display => GoogleFonts.dmSerifDisplay(
        fontSize: 38,
        height: 1.05,
        letterSpacing: -0.8,
        color: NytoColors.headline,
      );

  static TextStyle get title1 => GoogleFonts.dmSerifDisplay(
        fontSize: 32,
        height: 1.08,
        letterSpacing: -0.6,
        color: NytoColors.headline,
      );

  static TextStyle get title2 => GoogleFonts.dmSerifDisplay(
        fontSize: 26,
        height: 1.12,
        letterSpacing: -0.4,
        color: NytoColors.headline,
      );

  static TextStyle get title3 => GoogleFonts.dmSerifDisplay(
        fontSize: 21,
        height: 1.18,
        letterSpacing: -0.2,
        color: NytoColors.headline,
      );

  /// Prices and big stat numbers.
  static TextStyle get figure => GoogleFonts.dmSerifDisplay(
        fontSize: 24,
        height: 1.0,
        letterSpacing: -0.4,
        color: NytoColors.headline,
      );

  // ── Sans (DM Sans) ─────────────────────────────────────────────────────
  static TextStyle get headline => GoogleFonts.dmSans(
        fontSize: 17,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: NytoColors.headline,
      );

  static TextStyle get body => GoogleFonts.dmSans(
        fontSize: 15,
        height: 1.5,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.1,
        color: NytoColors.headline,
      );

  static TextStyle get bodyStrong => GoogleFonts.dmSans(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: NytoColors.headline,
      );

  static TextStyle get callout => GoogleFonts.dmSans(
        fontSize: 14,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: NytoColors.subtext,
      );

  static TextStyle get footnote => GoogleFonts.dmSans(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w500,
        color: NytoColors.subtext,
      );

  static TextStyle get caption => GoogleFonts.dmSans(
        fontSize: 12,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: NytoColors.muted,
      );

  /// 11px caps with wide tracking — sits above a serif title.
  static TextStyle get eyebrow => GoogleFonts.dmSans(
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.4,
        color: NytoColors.muted,
      );

  static TextStyle get button => GoogleFonts.dmSans(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: NytoColors.headline,
      );

  static TextStyle get label => GoogleFonts.dmSans(
        fontSize: 13,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: NytoColors.headline,
      );

  // ── Mono (JetBrains Mono) ──────────────────────────────────────────────
  static TextStyle get code => GoogleFonts.jetBrainsMono(
        fontSize: 22,
        height: 1.1,
        fontWeight: FontWeight.w600,
        letterSpacing: 4,
        color: NytoColors.headline,
      );

  static TextStyle get mono => GoogleFonts.jetBrainsMono(
        fontSize: 13,
        height: 1.2,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.6,
        color: NytoColors.headline,
      );
}

extension NytoTextColor on TextStyle {
  TextStyle on(Color color) => copyWith(color: color);
}
