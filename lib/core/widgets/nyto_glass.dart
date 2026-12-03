import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/theme/nyto_tokens.dart';

/// White card with hairline border and the one soft card shadow.
/// Prefer `NytoCard` from `nyto_ui.dart` in new code.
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
        boxShadow: fill == NytoColors.ctaTint ? null : NytoShadow.card,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: content,
      ),
    );
  }
}

/// Paper ground with one faint green bloom across the top edge — depth
/// without decoration.
class NytoAmbientField extends StatelessWidget {
  const NytoAmbientField({super.key, this.intense = false});

  final bool intense;

  @override
  Widget build(BuildContext context) {
    final a = intense ? 1.0 : 0.7;
    // A gradient makes BoxDecoration ignore `color`, so paint ground first.
    return IgnorePointer(
      child: ColoredBox(
        color: NytoColors.ground,
        child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.6, -1.25),
            radius: 1.1,
            colors: [
              const Color(0xFFCDDBC8).withValues(alpha: 0.42 * a),
              const Color(0xFFCDDBC8).withValues(alpha: 0.0),
            ],
            stops: const [0.0, 1.0],
          ),
        ),
        child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
