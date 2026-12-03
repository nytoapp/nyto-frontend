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
    with SingleTickerProviderStateMixin {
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
  void dispose() {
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
                                  child: CustomPaint(
                                    size: Size.square(faceBox * 0.7),
                                    painter: _FacePainter(t: _t, color: color),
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

/// Face that morphs: calm flat mouth + sleepy eyes → warm smile → big grin.
class _FacePainter extends CustomPainter {
  _FacePainter({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);

    // Face disc with soft depth.
    canvas.drawCircle(
      c.translate(0, r * 0.1),
      r * 0.96,
      Paint()
        ..color = color.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          colors: [
            Color.lerp(color, Colors.white, 0.28)!,
            color,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    final ink = Paint()..color = Colors.white;

    // Eyes — sleepy (flattened) when calm, round when energised.
    final unit = r / 66; // drawn at 132px; scales with the box.
    final eyeH = (7.0 + 8.0 * math.min(1.0, t * 1.6)) * unit;
    final eyeW = 9.0 * unit;
    final eyeY = r * 0.82;
    for (final dx in [-r * 0.34, r * 0.34]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(r + dx, eyeY),
          width: eyeW,
          height: eyeH,
        ),
        ink,
      );
    }

    // Mouth — flat (0) → soft smile (0.5) → wide grin (1).
    final mouthY = r * 1.22;
    final halfW = r * (0.26 + 0.14 * t);
    final curve = (14.0 * t * t * 1.4 + 10.0 * t) * unit;
    final path = Path()
      ..moveTo(r - halfW, mouthY)
      ..quadraticBezierTo(r, mouthY + curve * 1.6, r + halfW, mouthY);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2 * unit
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.t != t || old.color != color;
}
