import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/app_theme.dart';

/// Crisp editorial floating card — Airbnb / Timeleft / Luma tactile elevation.
/// Pure white card on warm porcelain canvas with subtle ambient shadow.
class NytoGlass extends StatelessWidget {
  const NytoGlass({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding,
    this.blur = 0,
    this.tint,
    this.borderColor,
    this.borderWidth = 1,
    this.height,
    this.width,
  });

  /// Elevated white card. Selected state gets crisp indigo tint + border.
  factory NytoGlass.panel({
    Key? key,
    required Widget child,
    double borderRadius = 20,
    EdgeInsetsGeometry? padding,
    bool selected = false,
  }) {
    return NytoGlass(
      key: key,
      borderRadius: borderRadius,
      padding: padding,
      tint: selected ? NytoColors.ctaTint : NytoColors.surfaceElevated,
      borderColor: selected ? NytoColors.cta : NytoColors.border,
      borderWidth: selected ? 1.6 : 1,
      child: child,
    );
  }

  /// Floating bar (bottom nav / sticky chrome).
  factory NytoGlass.bar({
    Key? key,
    required Widget child,
    EdgeInsetsGeometry? padding,
  }) {
    return NytoGlass(
      key: key,
      borderRadius: 0,
      padding: padding,
      tint: NytoColors.surfaceElevated,
      borderColor: NytoColors.border,
      borderWidth: 0.8,
      child: child,
    );
  }

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final Color? tint;
  final Color? borderColor;
  final double borderWidth;
  final double? height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final fill = tint ?? NytoColors.surfaceElevated;
    final stroke = borderColor ?? NytoColors.border;

    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }

    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: fill,
        border: Border.all(color: stroke, width: borderWidth),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF141416).withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: content,
      ),
    );
  }
}

/// Bright editorial porcelain canvas with a whisper-soft lavender/peach bloom
/// at the very top edge (like Luma & Timeleft) — zero darkness, zero mud.
class NytoAmbientField extends StatelessWidget {
  const NytoAmbientField({super.key, this.intense = false});

  final bool intense;

  @override
  Widget build(BuildContext context) {
    final a = intense ? 1.0 : 0.7;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: NytoColors.ground),
          Positioned(
            top: -120,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    NytoColors.cta.withValues(alpha: 0.09 * a),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -90,
            left: -90,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFFFFB5A7).withValues(alpha: 0.14 * a),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
