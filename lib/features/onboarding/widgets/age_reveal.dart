import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/widgets/age_band_copy.dart';

/// Editorial age reveal for DOB onboarding.
/// Age is the hero. Geometry is quiet. Copy is the social reading.
///
/// Plays once when the age appears or changes — no looping decoration.
class AgeReveal extends StatefulWidget {
  const AgeReveal({super.key, required this.age});

  final int age;

  @override
  State<AgeReveal> createState() => _AgeRevealState();
}

class _AgeRevealState extends State<AgeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _enter.value = 1;
    } else if (_enter.value == 0 && !_enter.isAnimating) {
      _enter.forward();
    }
  }

  @override
  void didUpdateWidget(covariant AgeReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.age != widget.age) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _enter.value = 1;
      } else {
        _enter.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxHeight.isFinite ? box.maxHeight : 320.0;
        // Stage shrinks with the space left so small phones never overflow.
        final stageH = (available - 72).clamp(120.0, 230.0);
        final digits = widget.age.toString().length;
        final ageSize = digits >= 3 ? stageH * 0.36 : stageH * 0.56;
        final caption = AgeBandCopy.forAge(widget.age);

        final ringT = CurvedAnimation(
          parent: _enter,
          curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
        );
        final numberT = CurvedAnimation(
          parent: _enter,
          curve: const Interval(0.05, 0.5, curve: Curves.easeOutCubic),
        );
        final copyT = CurvedAnimation(
          parent: _enter,
          curve: const Interval(0.4, 1.0, curve: Curves.easeOutCubic),
        );

        return Semantics(
          label: 'You are ${widget.age}. $caption',
          excludeSemantics: true,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: stageH,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    FadeTransition(
                      opacity: ringT,
                      child: Container(
                        width: stageH * 1.05,
                        height: stageH * 1.05,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              NytoColors.cta.withValues(alpha: 0.16),
                              NytoColors.cta.withValues(alpha: 0.05),
                              NytoColors.cta.withValues(alpha: 0),
                            ],
                            stops: const [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: ringT,
                      builder: (context, _) => CustomPaint(
                        size: Size(stageH * 1.2, stageH),
                        painter: _AgeFramePainter(
                          enter: ringT.value,
                          seed: widget.age,
                        ),
                      ),
                    ),
                    FadeTransition(
                      opacity: numberT,
                      child: ScaleTransition(
                        scale:
                            Tween<double>(begin: 0.94, end: 1).animate(numberT),
                        child: Text(
                          '${widget.age}',
                          textAlign: TextAlign.center,
                          style: NytoText.display.copyWith(
                            fontSize: ageSize,
                            height: 1,
                            letterSpacing: -ageSize * 0.04,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: NytoSpace.xs),
              FadeTransition(
                opacity: copyT,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.15),
                    end: Offset.zero,
                  ).animate(copyT),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: NytoSpace.lg),
                    child: Text(
                      caption,
                      textAlign: TextAlign.center,
                      style: NytoText.title3.copyWith(
                        color: NytoColors.subtext,
                        fontSize: 19,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Two intentional arcs + two accent points. Editorial, not HUD.
class _AgeFramePainter extends CustomPainter {
  _AgeFramePainter({required this.enter, required this.seed});

  final double enter;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final t = enter.clamp(0.0, 1.0);
    if (t <= 0) return;
    final r = math.min(size.width, size.height) * 0.44;
    final start = -math.pi * 0.72 + seed * 0.02;

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      start,
      math.pi * 1.35 * t,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = NytoColors.cta.withValues(alpha: 0.55 * t),
    );

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 1.12),
      math.pi * 0.2,
      math.pi * 0.7 * t,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = NytoColors.headline.withValues(alpha: 0.14 * t),
    );

    for (final frac in [0.0, 1.0]) {
      final a = start + math.pi * 1.35 * t * frac;
      final p = Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r);
      canvas.drawCircle(
        p,
        3,
        Paint()..color = NytoColors.cta.withValues(alpha: t),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AgeFramePainter oldDelegate) {
    return oldDelegate.enter != enter || oldDelegate.seed != seed;
  }
}
