import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Social energy — a face that morphs as you slide
/// (Introverted → Ambiverted → Extroverted). The one deliberately playful
/// moment in onboarding.
class EnergyStep extends StatefulWidget {
  const EnergyStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<EnergyStep> createState() => _EnergyStepState();
}

class _EnergyStepState extends State<EnergyStep>
    with TickerProviderStateMixin {
  /// Slow idle loop: breathing, blinks, steam and the wave.
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  /// Continuous 0..1 (0 introverted · 0.5 ambiverted · 1 extroverted).
  double _t = 0.5;
  int _stop = 1;
  late final AnimationController _snap;
  double _snapFrom = 0.5;
  double _snapTo = 0.5;

  static const _tags = <String>[
    'Deep one-on-ones',
    'Easy, balanced flow',
    'Big table energy',
  ];

  @override
  void initState() {
    super.initState();
    _snap = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(_onSnapTick);
    final i = OnboardingOptions.socialEnergies
        .indexWhere((e) => e.id == widget.data.socialEnergy);
    if (i >= 0) _stop = i;
    _t = _stop / 2.0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _idle.stop();
    } else if (!_idle.isAnimating) {
      _idle.repeat();
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _snap.dispose();
    super.dispose();
  }

  /// Soft green when calm → forest → deep forest when lively.
  Color get _color {
    if (_t < 0.5) {
      return Color.lerp(NytoColors.ctaSoft, NytoColors.cta, _t / 0.5)!;
    }
    return Color.lerp(NytoColors.cta, NytoColors.ctaDeep, (_t - 0.5) / 0.5)!;
  }

  void _setStop(int stop, {bool animate = true}) {
    final next = stop.clamp(0, 2);
    if (next != _stop) HapticFeedback.selectionClick();
    _stop = next;
    final to = next / 2.0;
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      setState(() => _t = to);
      return;
    }
    _snapFrom = _t;
    _snapTo = to;
    _snap
      ..reset()
      ..forward();
  }

  void _onSnapTick() {
    if (!mounted) return;
    final v = Curves.easeOutCubic.transform(_snap.value);
    setState(() => _t = _snapFrom + (_snapTo - _snapFrom) * v);
  }

  void _dragTo(double dx, double width) {
    _snap.stop();
    final t = (dx / width).clamp(0.0, 1.0);
    final nearest = (t * 2).round();
    if (nearest != _stop) {
      HapticFeedback.selectionClick();
      _stop = nearest;
    }
    setState(() => _t = t);
  }

  void _go() {
    widget.data.socialEnergy = OnboardingOptions.socialEnergies[_stop].id;
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    final opt = OnboardingOptions.socialEnergies[_stop];
    final color = _color;

    return OnboardingScaffold(
      step: 7,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(label: 'Continue', onPressed: _go),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OnboardingTitle(
            'What’s your social energy?',
            subtitle: 'Slide to match how you show up at a table.',
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final faceBox = (box.maxHeight - 250).clamp(96.0, 180.0);
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ExcludeSemantics(
                          child: SizedBox(
                            height: faceBox,
                            width: faceBox,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      colors: [
                                        color.withValues(alpha: 0.18),
                                        color.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                  child: SizedBox.square(dimension: faceBox),
                                ),
                                Transform.scale(
                                  scale: 0.94 + 0.1 * _t,
                                  child: AnimatedBuilder(
                                    animation: _idle,
                                    builder: (context, _) => CustomPaint(
                                      size: Size.square(faceBox * 0.7),
                                      painter: _FacePainter(
                                        t: _t,
                                        color: color,
                                        idle: _idle.value,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: NytoSpace.lg),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          switchInCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: child,
                          ),
                          child: Semantics(
                            key: ValueKey(_stop),
                            liveRegion: true,
                            child: Column(
                              children: [
                                Text(
                                  _tags[_stop].toUpperCase(),
                                  style: NytoText.eyebrow.copyWith(
                                    color: NytoColors.cta,
                                  ),
                                ),
                                const SizedBox(height: NytoSpace.xs),
                                Text(opt.label, style: NytoText.title1),
                                const SizedBox(height: NytoSpace.xs),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: NytoSpace.md,
                                  ),
                                  child: Text(
                                    opt.hint,
                                    textAlign: TextAlign.center,
                                    style: NytoText.body.copyWith(
                                      color: NytoColors.subtext,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: NytoSpace.xxl),
                        Semantics(
                          slider: true,
                          label: 'Social energy',
                          value: opt.label,
                          increasedValue: _stop < 2
                              ? OnboardingOptions.socialEnergies[_stop + 1].label
                              : null,
                          decreasedValue: _stop > 0
                              ? OnboardingOptions.socialEnergies[_stop - 1].label
                              : null,
                          onIncrease:
                              _stop < 2 ? () => _setStop(_stop + 1) : null,
                          onDecrease:
                              _stop > 0 ? () => _setStop(_stop - 1) : null,
                          child: ExcludeSemantics(
                            child: _EnergySlider(
                              t: _t,
                              color: color,
                              onDrag: _dragTo,
                              onRelease: () => _setStop(_stop),
                              onTapStop: _setStop,
                            ),
                          ),
                        ),
                        const SizedBox(height: NytoSpace.xs),
                        ExcludeSemantics(
                          child: Row(
                            children: [
                              for (var i = 0; i < 3; i++)
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _setStop(i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: NytoSpace.xs,
                                      ),
                                      child: Text(
                                        OnboardingOptions
                                            .socialEnergies[i].label,
                                        textAlign: switch (i) {
                                          0 => TextAlign.left,
                                          1 => TextAlign.center,
                                          _ => TextAlign.right,
                                        },
                                        style: NytoText.caption.copyWith(
                                          color: i == _stop
                                              ? NytoColors.ctaDeep
                                              : NytoColors.muted,
                                          fontWeight: i == _stop
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: NytoSpace.md),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EnergySlider extends StatelessWidget {
  const _EnergySlider({
    required this.t,
    required this.color,
    required this.onDrag,
    required this.onRelease,
    required this.onTapStop,
  });

  final double t;
  final Color color;
  final void Function(double dx, double width) onDrag;
  final VoidCallback onRelease;
  final ValueChanged<int> onTapStop;

  static const _thumb = 30.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        final usable = width - _thumb;
        final x = t * usable;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final tt =
                ((d.localPosition.dx - _thumb / 2) / usable).clamp(0.0, 1.0);
            onTapStop((tt * 2).round());
          },
          onHorizontalDragUpdate: (d) =>
              onDrag(d.localPosition.dx - _thumb / 2, usable),
          onHorizontalDragEnd: (_) => onRelease(),
          onHorizontalDragCancel: onRelease,
          child: SizedBox(
            height: 48,
            child: Stack(
              alignment: Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: _thumb / 2,
                  right: _thumb / 2,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: NytoColors.surfaceHighlight,
                      borderRadius: BorderRadius.circular(NytoRadius.pill),
                    ),
                  ),
                ),
                Positioned(
                  left: _thumb / 2,
                  child: Container(
                    width: x,
                    height: 6,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(NytoRadius.pill),
                    ),
                  ),
                ),
                for (final s in [0.0, 0.5, 1.0])
                  Positioned(
                    left: _thumb / 2 + s * usable - 4,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: t >= s - 0.001
                            ? color
                            : NytoColors.borderStrong,
                      ),
                    ),
                  ),
                Positioned(
                  left: x,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: NytoColors.surfaceElevated,
                      border: Border.all(color: color, width: 3),
                      boxShadow: NytoShadow.card,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A face with character at every point: content and inward (introvert),
/// easy and warm (ambivert), bright and open (extrovert). Never sad,
/// never manic.
class _FacePainter extends CustomPainter {
  _FacePainter({required this.t, required this.color, this.idle = 0});

  final double t;
  final Color color;

  /// 0..1 idle loop (6 s).
  final double idle;

  static double _ss(double a, double b, double x) {
    final v = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final unit = r / 66;

    // Soft contact shadow.
    canvas.drawCircle(
      c.translate(0, r * 0.1),
      r * 0.96,
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );

    // Gentle breathing bob (livelier for extroverts).
    final bob = math.sin(idle * 2 * math.pi * 2) * (1.4 + 1.2 * t) * unit;
    canvas.save();
    canvas.translate(0, bob);

    // Introverts tilt in thought; extroverts lean in a touch.
    final tilt = -0.13 * (1 - _ss(0.0, 0.5, t)) + 0.05 * _ss(0.6, 1.0, t);
    canvas.save();
    canvas.translate(r, r);
    canvas.rotate(tilt);
    canvas.translate(-r, -r);

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          colors: [Color.lerp(color, Colors.white, 0.28)!, color],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    const ink = Colors.white;
    final eyeY = r * 0.84;
    final open = _ss(0.18, 0.5, t);

    // Warm cheeks: strongest when calm.
    final blush = Paint()
      ..color = const Color(0xFFF7D2C4).withValues(alpha: 0.16 - 0.08 * t);
    for (final dx in [-r * 0.5, r * 0.5]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(r + dx, r * 1.08),
          width: 18 * unit,
          height: 10 * unit,
        ),
        blush,
      );
    }

    for (final dx in [-r * 0.33, r * 0.33]) {
      final ec = Offset(r + dx, eyeY);
      // Closed, contented eyes (soft arcs).
      if (open < 1) {
        canvas.drawArc(
          Rect.fromCenter(center: ec, width: 15 * unit, height: 11 * unit),
          0.25,
          math.pi - 0.5,
          false,
          Paint()
            ..color = ink.withValues(alpha: 1 - open)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.6 * unit
            ..strokeCap = StrokeCap.round,
        );
      }
      // Open eyes, a little bigger and brighter as energy rises.
      if (open > 0) {
        // Natural blink twice per loop.
        double blink = 1;
        for (final at in [0.42, 0.88]) {
          final d = (idle - at).abs();
          if (d < 0.02) blink = math.min(blink, 0.1 + 0.9 * (d / 0.02));
        }
        final h = (11 + 4 * t) * unit * open * blink;
        canvas.drawOval(
          Rect.fromCenter(center: ec, width: 9.5 * unit, height: h),
          Paint()..color = ink.withValues(alpha: open),
        );
      }
    }

    // Smile: gentle and small, to warm, to a friendly open smile.
    final mouthY = r * 1.2;
    final halfW = r * (0.17 + 0.13 * t);
    final depth = (6 + 10 * t) * unit;
    final smile = Path()
      ..moveTo(r - halfW, mouthY)
      ..quadraticBezierTo(r, mouthY + depth * 1.6, r + halfW, mouthY);
    final openMouth = _ss(0.62, 1.0, t);
    if (openMouth > 0) {
      final fill = Path()
        ..moveTo(r - halfW, mouthY)
        ..quadraticBezierTo(r, mouthY + depth * 1.6, r + halfW, mouthY)
        ..quadraticBezierTo(r, mouthY + 2 * unit, r - halfW, mouthY)
        ..close();
      canvas.drawPath(
        fill,
        Paint()..color = ink.withValues(alpha: 0.95 * openMouth),
      );
    }
    canvas.drawPath(
      smile,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * unit
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    canvas.restore(); // bob

    _drawCup(canvas, r, unit, 1 - _ss(0.08, 0.42, t));
    _drawWave(canvas, r, unit, _ss(0.6, 0.95, t));

    // A little sparkle of social energy around the extrovert.
    final rays = _ss(0.7, 1.0, t);
    if (rays > 0) {
      void star(Offset p, double s) {
        final path = Path()
          ..moveTo(p.dx, p.dy - s)
          ..quadraticBezierTo(p.dx, p.dy, p.dx + s, p.dy)
          ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + s)
          ..quadraticBezierTo(p.dx, p.dy, p.dx - s, p.dy)
          ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - s)
          ..close();
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: rays));
      }

      star(Offset(r * 1.98, r * 0.12), 9 * unit * rays);
      star(Offset(r * 2.18, r * 0.62), 5.5 * unit * rays);
      star(Offset(r * -0.12, r * 0.28), 6 * unit * rays);
    }
  }

  /// Introvert: a warm cup of chai, steam curling up.
  void _drawCup(Canvas canvas, double r, double unit, double a) {
    if (a <= 0) return;
    final base = Offset(r * 1.86, r * 1.72);
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(1.5);
    canvas.translate(-base.dx, -base.dy);
    final cream = const Color(0xFFFFFBF2).withValues(alpha: a);
    final body = RRect.fromRectAndCorners(
      Rect.fromCenter(center: base, width: 26 * unit, height: 22 * unit),
      bottomLeft: Radius.circular(9 * unit),
      bottomRight: Radius.circular(9 * unit),
      topLeft: Radius.circular(3 * unit),
      topRight: Radius.circular(3 * unit),
    );
    canvas.drawRRect(
      body.shift(Offset(0, 2 * unit)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.10 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(body, Paint()..color = cream);
    // Chai line.
    canvas.drawLine(
      base.translate(-10 * unit, -6 * unit),
      base.translate(10 * unit, -6 * unit),
      Paint()
        ..color = const Color(0xFFC89B6D).withValues(alpha: a)
        ..strokeWidth = 2.4 * unit
        ..strokeCap = StrokeCap.round,
    );
    // Handle.
    canvas.drawArc(
      Rect.fromCenter(
        center: base.translate(14 * unit, 0),
        width: 11 * unit,
        height: 11 * unit,
      ),
      -math.pi / 2,
      math.pi,
      false,
      Paint()
        ..color = cream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * unit,
    );
    // Two curls of steam, rising and fading on a loop.
    for (var k = 0; k < 2; k++) {
      final ph = (idle * 2 + k * 0.5) % 1.0;
      final rise = ph * 16 * unit;
      final fade = (math.sin(ph * math.pi)).clamp(0.0, 1.0) * a;
      final x0 = base.dx + (k == 0 ? -5 : 4) * unit;
      final y0 = base.dy - 14 * unit - rise;
      final path = Path()
        ..moveTo(x0, y0)
        ..cubicTo(x0 - 4 * unit, y0 - 4 * unit, x0 + 4 * unit, y0 - 8 * unit,
            x0, y0 - 12 * unit);
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.85 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * unit
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  /// Extrovert: a friendly wave.
  void _drawWave(Canvas canvas, double r, double unit, double a) {
    if (a <= 0) return;
    final wrist = Offset(r * 2.12, r * 1.18);
    final swing = math.sin(idle * 2 * math.pi * 3) * 0.32;
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(0.28 + swing);
    canvas.scale(1.55 * a);
    // One clean silhouette: palm, four fingers, thumb.
    final hand = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(-10 * unit, -16 * unit, 20 * unit, 17 * unit),
        Radius.circular(7 * unit),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(-16 * unit, -13 * unit, 11 * unit, 5 * unit),
        Radius.circular(2.5 * unit),
      ));
    for (var f = 0; f < 4; f++) {
      final fx = (-7.5 + f * 5) * unit;
      final len = (f == 0 || f == 3 ? 11 : 14) * unit;
      hand.addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(fx - 2.4 * unit, -14 * unit - len, 4.8 * unit, len + 6 * unit),
        Radius.circular(2.4 * unit),
      ));
    }
    final merged = Path.combine(PathOperation.union, hand, Path());
    canvas.drawPath(
      merged.shift(Offset(0, 2 * unit)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      merged,
      Paint()..color = Color.lerp(color, Colors.white, 0.3)!,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.t != t || old.color != color || old.idle != idle;
}
