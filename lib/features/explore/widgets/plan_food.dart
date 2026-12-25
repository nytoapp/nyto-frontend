import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Food marks and menus, shared by the plan page, plan cards and venue pages.

extension PlanDietaryLook on PlanDietary {
  /// FSSAI convention: green for veg and vegan, red-brown for non-veg.
  Color get color => switch (this) {
    PlanDietary.veg || PlanDietary.vegan => const Color(0xFF1E8E3E),
    PlanDietary.nonVeg => const Color(0xFFB3261E),
  };
}

/// The square-and-dot mark Indian diners read at a glance.
class DietaryMark extends StatelessWidget {
  const DietaryMark(this.dietary, {super.key, this.size = 14, this.onDark = false});

  final PlanDietary dietary;
  final double size;

  /// Sits on a photo: give it a white plate so it stays legible.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = dietary.color;
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        border: Border.all(color: c, width: size / 9),
        borderRadius: BorderRadius.circular(size / 6),
      ),
      alignment: Alignment.center,
      child: dietary == PlanDietary.nonVeg
          // Non-veg is a triangle in the current FSSAI mark.
          ? CustomPaint(size: Size.square(size * 0.5), painter: _Triangle(c))
          : Container(
              width: size * 0.48,
              height: size * 0.48,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
    );
    if (!onDark) return mark;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size / 4)),
      child: mark,
    );
  }
}

class _Triangle extends CustomPainter {
  const _Triangle(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width / 2, 0)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Triangle old) => old.color != color;
}

/// Mark plus label, e.g. "▣ Pure veg", as a pill.
class DietaryPill extends StatelessWidget {
  const DietaryPill(this.dietary, {super.key, this.onPhoto = false});

  final PlanDietary dietary;
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    final c = dietary.color;
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
      decoration: BoxDecoration(
        color: onPhoto ? Colors.white : c.withValues(alpha: DsMode.isDark ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: onPhoto ? null : Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DietaryMark(dietary, size: 13),
          const SizedBox(width: 6),
          Text(dietary.label, style: DsText.labelSm.c(onPhoto ? c : (DsMode.isDark ? Color.lerp(c, Colors.white, 0.45)! : c))),
        ],
      ),
    );
  }
}

/// A menu as numbered courses: "01  Smoked tomato rasam…".
class MenuCourses extends StatelessWidget {
  const MenuCourses({super.key, required this.menu, required this.accent});

  final PlanMenu menu;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < menu.courses.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 2 : 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    (i + 1).toString().padLeft(2, '0'),
                    style: DsText.labelSm.c(accent).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                Expanded(child: Text(_course(menu.courses[i]), style: DsText.callout.c(DsColors.ink))),
              ],
            ),
          ),
      ],
    );
  }

  /// Drops roman-numeral prefixes some menus carry ("II SECOND — Sea bass").
  static String _course(String raw) =>
      raw.replaceFirst(RegExp(r'^(?:[IVX]+\s+)?(?:FIRST|SECOND|THIRD|FOURTH|FIFTH)\s*[—–-]\s*', caseSensitive: false), '');
}
