import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The NYTO opening: the manager's wordmark, brought to life.
///
/// The ring of the O draws itself, the dot lands with a ripple, N-Y-T rise
/// in one by one, and the tagline settles underneath, all over a deep
/// night ground with slow drifting colour light. Every pixel of the logo is
/// the original artwork; only how it arrives is animated.
class NytoBrandSplash extends StatefulWidget {
  const NytoBrandSplash({super.key, this.leaving = false});

  /// When true the logo lifts away (used just before the next screen).
  final bool leaving;

  /// Matches the native window colour so launch has no seam.
  static const Color ink = Color(0xFF05070A);
  static const String art = 'assets/brand/nyto_logo_wordmark.png';

  /// Length of the arrival animation.
  static const Duration intro = Duration(milliseconds: 2600);

  @override
  State<NytoBrandSplash> createState() => _NytoBrandSplashState();
}

class _NytoBrandSplashState extends State<NytoBrandSplash>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: NytoBrandSplash.intro,
  )..forward();
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();
  late final AnimationController _leave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  bool _tapped = false;

  @override
  void initState() {
    super.initState();
    _intro.addListener(() {
      if (!_tapped && _intro.value >= 0.47) {
        _tapped = true;
        HapticFeedback.lightImpact();
      }
    });
  }

  @override
  void didUpdateWidget(covariant NytoBrandSplash old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) _leave.forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    _drift.dispose();
    _leave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: ColoredBox(
        color: NytoBrandSplash.ink,
        child: Semantics(
          label: 'NYTO. What’s alive tonight',
          excludeSemantics: true,
          child: AnimatedBuilder(
            animation: Listenable.merge([_intro, _drift, _leave]),
            builder: (context, _) {
              final t = _intro.value;
              final out = Curves.easeInCubic.transform(_leave.value);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _AuroraPainter(
                      phase: _drift.value,
                      strength: _seg(t, 0.0, 0.55, Curves.easeOut) * (1 - out),
                    ),
                  ),
                  Center(
                    child: Opacity(
                      opacity: (1 - out).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 1 + 0.14 * out,
                        child: ImageFiltered(
                          enabled: out > 0,
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: out * 12,
                            sigmaY: out * 12,
                            tileMode: TileMode.decal,
                          ),
                          child: _Logo(t: t, breath: _drift.value),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

double _seg(double t, double a, double b, [Curve c = Curves.linear]) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return c.transform((t - a) / (b - a));
}

/// Positions inside the 2240x880 wordmark artwork, as fractions.
class _Art {
  static const double aspect = 880 / 2240;
  static const Rect n = Rect.fromLTRB(0.150, 0.20, 0.280, 0.69);
  static const Rect y = Rect.fromLTRB(0.312, 0.20, 0.438, 0.69);
  static const Rect tee = Rect.fromLTRB(0.465, 0.20, 0.605, 0.69);
  static const Rect o = Rect.fromLTRB(0.630, 0.21, 0.812, 0.68);
  static const Rect tagline = Rect.fromLTRB(0.20, 0.77, 0.80, 0.88);
  static const Offset oCenter = Offset(1616 / 2240, 392 / 880);
  static const Offset dot = Offset(1723 / 2240, 284 / 880);
}

class _Logo extends StatelessWidget {
  const _Logo({required this.t, required this.breath});

  final double t;
  final double breath;

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.sizeOf(context).width * 0.88, 500.0);
    final h = w * _Art.aspect;
    const image = Image(
      image: AssetImage(NytoBrandSplash.art),
      fit: BoxFit.fill,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );

    Widget shaped(CustomClipper<Path> c, Widget child) => Positioned.fill(
      child: ClipPath(clipper: c, child: child),
    );

    Widget part(Rect r, Widget child) => Positioned.fill(
      child: ClipRect(clipper: _FracClip(r), child: child),
    );

    Widget letter(Rect r, double start) {
      final p = _seg(t, start, start + 0.30, Curves.easeOutCubic);
      return part(
        r,
        Opacity(
          opacity: p,
          child: Transform.translate(
            offset: Offset(0, (1 - p) * h * 0.16),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: (1 - p) * 6,
                sigmaY: (1 - p) * 6,
                tileMode: TileMode.decal,
              ),
              child: image,
            ),
          ),
        ),
      );
    }

    // Ring: drawn clockwise from just past the gap, round to the dot.
    final ring = _seg(t, 0.04, 0.50, Curves.easeInOutCubic);
    final dotPop = _seg(t, 0.46, 0.62, Curves.elasticOut);
    final ripple = _seg(t, 0.48, 0.85, Curves.easeOutCubic);
    final tag = _seg(t, 0.70, 1.0, Curves.easeOutCubic);
    final glow =
        _seg(t, 0.30, 0.80, Curves.easeOut) *
        (0.82 + 0.18 * math.sin(breath * 2 * math.pi));
    final sheen = _seg(t, 0.78, 1.0, Curves.easeInOutSine);
    // Glowing head that leads the ring as it draws.
    final tipAngle = -0.42 + ring * 2 * math.pi;
    final tipR = w * 152 / 2240;
    final tipFade = ring <= 0 ? 0.0 : (1 - _seg(ring, 0.86, 1.0));

    final center = Offset(_Art.oCenter.dx * w, _Art.oCenter.dy * h);
    final dot = Offset(_Art.dot.dx * w, _Art.dot.dy * h);

    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Soft bloom behind the ring.
          Positioned(
            left: center.dx - w * 0.30,
            top: center.dy - w * 0.30,
            width: w * 0.60,
            height: w * 0.60,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFB04FD0).withValues(alpha: 0.26 * glow),
                      const Color(0xFFB04FD0).withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          shaped(
            const _RingClip(),
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => SweepGradient(
                center: Alignment(
                  _Art.oCenter.dx * 2 - 1,
                  _Art.oCenter.dy * 2 - 1,
                ),
                transform: const GradientRotation(-0.42),
                colors: const [
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                  Colors.transparent,
                ],
                stops: [0, ring, (ring + 0.012).clamp(0.0, 1.0), 1],
              ).createShader(bounds),
              child: image,
            ),
          ),
          // The dot lands last, with a ripple.
          shaped(
            const _DotClip(),
            Transform.scale(
              scale: dotPop,
              origin: Offset(dot.dx - w / 2, dot.dy - h / 2),
              child: image,
            ),
          ),
          if (ripple > 0 && ripple < 1)
            Positioned(
              left: dot.dx - w * 0.08 * ripple,
              top: dot.dy - w * 0.08 * ripple,
              width: w * 0.16 * ripple,
              height: w * 0.16 * ripple,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(
                        0xFFEC4899,
                      ).withValues(alpha: 0.7 * (1 - ripple)),
                      width: 1.6,
                    ),
                  ),
                ),
              ),
            ),
          letter(_Art.n, 0.30),
          letter(_Art.y, 0.38),
          letter(_Art.tee, 0.46),
          if (tipFade > 0)
            Positioned(
              left: center.dx + tipR * math.cos(tipAngle) - w * 0.045,
              top: center.dy + tipR * math.sin(tipAngle) - w * 0.045,
              width: w * 0.09,
              height: w * 0.09,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.85 * tipFade),
                        const Color(
                          0xFFE879C9,
                        ).withValues(alpha: 0.45 * tipFade),
                        const Color(0xFFE879C9).withValues(alpha: 0),
                      ],
                      stops: const [0, 0.25, 1],
                    ),
                  ),
                ),
              ),
            ),
          // One pass of light across the finished wordmark.
          if (sheen > 0 && sheen < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (b) {
                    final x = -0.4 + sheen * 1.8;
                    return LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: 0.55),
                        Colors.white.withValues(alpha: 0),
                      ],
                      stops: [
                        (x - 0.12).clamp(0.0, 1.0),
                        x.clamp(0.0, 1.0),
                        (x + 0.12).clamp(0.0, 1.0),
                      ],
                    ).createShader(b);
                  },
                  child: ClipRect(
                    clipper: const _FracClip(Rect.fromLTRB(0, 0, 1, 0.72)),
                    child: image,
                  ),
                ),
              ),
            ),
          part(
            _Art.tagline,
            Opacity(
              opacity: tag,
              child: Transform.translate(
                offset: Offset(0, (1 - tag) * 8),
                child: image,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FracClip extends CustomClipper<Rect> {
  const _FracClip(this.r);

  final Rect r;

  @override
  Rect getClip(Size s) => Rect.fromLTRB(
    r.left * s.width,
    r.top * s.height,
    r.right * s.width,
    r.bottom * s.height,
  );

  @override
  bool shouldReclip(_FracClip old) => old.r != r;
}

const double _dotR = 42 / 2240;

Path _dotPath(Size s) => Path()
  ..addOval(
    Rect.fromCircle(
      center: Offset(_Art.dot.dx * s.width, _Art.dot.dy * s.height),
      radius: _dotR * s.width,
    ),
  );

/// The O artwork without its dot.
class _RingClip extends CustomClipper<Path> {
  const _RingClip();

  @override
  Path getClip(Size s) {
    final r = _Art.o;
    final box = Path()
      ..addRect(
        Rect.fromLTRB(
          r.left * s.width,
          r.top * s.height,
          r.right * s.width,
          r.bottom * s.height,
        ),
      );
    return Path.combine(PathOperation.difference, box, _dotPath(s));
  }

  @override
  bool shouldReclip(_RingClip old) => false;
}

class _DotClip extends CustomClipper<Path> {
  const _DotClip();

  @override
  Path getClip(Size s) => _dotPath(s);

  @override
  bool shouldReclip(_DotClip old) => false;
}

/// Two slow pools of the logo's own violet and magenta, drifting in the dark.
class _AuroraPainter extends CustomPainter {
  _AuroraPainter({required this.phase, required this.strength});

  final double phase;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final a = phase * 2 * math.pi;
    void pool(Offset c, double r, Color color, double alpha) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * strength),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    final w = size.width, h = size.height;
    pool(
      Offset(w * (0.22 + 0.06 * math.sin(a)), h * (0.30 + 0.04 * math.cos(a))),
      w * 0.85,
      const Color(0xFF6D5BEA),
      0.20,
    );
    pool(
      Offset(w * (0.82 + 0.05 * math.cos(a)), h * (0.70 + 0.05 * math.sin(a))),
      w * 0.80,
      const Color(0xFFE0459B),
      0.14,
    );
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.phase != phase || old.strength != strength;
}
