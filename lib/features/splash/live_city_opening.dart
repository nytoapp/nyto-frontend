import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/splash/nyto_brand_splash.dart';

/// The part of the day decides what the opening screen talks about.
enum DayPart {
  morning('This morning', 'Chai, runs and slow breakfasts.'),
  afternoon('This afternoon', 'Lunch meetups and long afternoons.'),
  evening('This evening', 'Dinners, games and good company.'),
  late('Tomorrow', 'Tomorrow is already filling up.');

  const DayPart(this.eyebrow, this.mood);

  final String eyebrow;
  final String mood;

  static DayPart of(DateTime t) {
    final h = t.hour;
    if (h < 12) return morning;
    if (h >= 12 && h < 17) return afternoon;
    if (h >= 17 && h < 22) return evening;
    return late;
  }
}

/// What the opening screen counts: plans on the day it talks about.
class CityPulse {
  const CityPulse({required this.count, required this.scope, required this.plans});

  final int count;

  /// "today", "tomorrow" or "this week": whichever has plans to show.
  final String scope;
  final List<PlanCard> plans;

  static CityPulse from(ExploreFeed feed, DateTime now) {
    final seen = <String>{};
    final all =
        <PlanCard>[
            if (feed.featured != null) feed.featured!,
            ...feed.forYou,
            ...feed.instant,
            ...feed.open,
            ...feed.comingSoon,
          ].where((p) => seen.add(p.id) && p.startsAt.isAfter(now.subtract(const Duration(hours: 2)))).toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final focus = DayPart.of(now) == DayPart.late ? now.add(const Duration(days: 1)) : now;
    final onDay = all.where((p) => sameDay(p.startsAt.toLocal(), focus)).toList();
    if (onDay.isNotEmpty) return CityPulse(count: onDay.length, scope: sameDay(focus, now) ? 'today' : 'tomorrow', plans: onDay);
    final week = all.where((p) => p.startsAt.isBefore(now.add(const Duration(days: 7)))).toList();
    return CityPulse(count: week.length, scope: 'this week', plans: week.isEmpty ? all : week);
  }
}

/// First screen for anyone not signed in: Hyderabad, live, right now.
///
/// No video and no slides. A pulse shows how many plans are on, real plan
/// names drift past, and one swipe up drops you into Explore as a guest.
class LiveCityOpening extends StatefulWidget {
  const LiveCityOpening({super.key, this.repository});

  final ExploreRepository? repository;

  @override
  State<LiveCityOpening> createState() => _LiveCityOpeningState();
}

class _LiveCityOpeningState extends State<LiveCityOpening> with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat();
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  final DateTime _now = DateTime.now();
  late final DayPart _part = DayPart.of(_now);
  CityPulse? _city;
  bool _failed = false;
  double _drag = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final feed = await (widget.repository ?? exploreRepository).feed(city: LocationPrefs.launchCity);
      if (mounted) setState(() => _city = CityPulse.from(feed, DateTime.now()));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _enter.dispose();
    super.dispose();
  }

  Future<void> _explore() async {
    if (_leaving) return;
    _leaving = true;
    HapticFeedback.lightImpact();
    await Navigator.of(context).pushReplacement(_riseRoute(const HomeScreen()));
  }

  Future<void> _signIn() async {
    final ok = await requireMember(context, face: JoinFace.signIn);
    if (ok && mounted) await _explore();
  }

  void _onDragUpdate(DragUpdateDetails d) => setState(() => _drag = (_drag + d.delta.dy).clamp(-220.0, 0.0));

  void _onDragEnd(DragEndDetails d) {
    if (_drag < -90 || (d.primaryVelocity ?? 0) < -500) {
      unawaited(_explore());
    } else {
      setState(() => _drag = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pull = (-_drag / 220).clamp(0.0, 1.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: NytoBrandSplash.ink,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Aurora(animation: _pulse),
              SafeArea(
                child: AnimatedContainer(
                  duration: _drag == 0 ? const Duration(milliseconds: 320) : Duration.zero,
                  curve: Curves.easeOutBack,
                  transform: Matrix4.translationValues(0, _drag * 0.6, 0),
                  child: Opacity(
                    opacity: 1 - pull * 0.5,
                    child: Column(
                      children: [
                        _TopBar(onSignIn: _signIn),
                        const Spacer(flex: 2),
                        _Reveal(
                          animation: _enter,
                          start: 0.0,
                          child: Text(_part.eyebrow.toUpperCase(), style: DsText.eyebrow.c(const Color(0xFFFFB199))),
                        ),
                        const SizedBox(height: 10),
                        _Reveal(
                          animation: _enter,
                          start: 0.1,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Text(_part.mood, textAlign: TextAlign.center, style: DsText.title1.c(Colors.white)),
                          ),
                        ),
                        const SizedBox(height: 24),
                        // Shrinks on short screens so nothing is ever cut off.
                        Flexible(
                          flex: 8,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _Reveal(
                              animation: _enter,
                              start: 0.25,
                              child: _PulseDial(animation: _pulse, city: _city, failed: _failed),
                            ),
                          ),
                        ),
                        const Spacer(flex: 2),
                        _Reveal(
                          animation: _enter,
                          start: 0.45,
                          child: _PlanTicker(plans: _city?.plans ?? const []),
                        ),
                        const SizedBox(height: 28),
                        _Reveal(
                          animation: _enter,
                          start: 0.6,
                          child: _SwipeCue(animation: _pulse, onTap: _explore),
                        ),
                        const SizedBox(height: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Route<void> _riseRoute(Widget page) => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 620),
  pageBuilder: (_, __, ___) => page,
  transitionsBuilder: (_, a, __, child) {
    final c = CurvedAnimation(parent: a, curve: Curves.easeOutQuart);
    return SlideTransition(
      position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(c),
      child: FadeTransition(opacity: c, child: child),
    );
  },
);

class _Reveal extends StatelessWidget {
  const _Reveal({required this.animation, required this.start, required this.child});

  final Animation<double> animation;
  final double start;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = CurvedAnimation(
      parent: animation,
      curve: Interval(start, math.min(1, start + 0.45), curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: c,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(c),
        child: child,
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 14, 0),
      child: Row(
        children: [
          Image.asset(NytoBrandSplash.art, height: 26, filterQuality: FilterQuality.medium),
          const Spacer(),
          TextButton(
            onPressed: onSignIn,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text('Sign in', style: DsText.labelSm.c(Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// Two slow pools of coral and magenta light breathing in the dark.
class _Aurora extends StatelessWidget {
  const _Aurora({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (_, __) {
        final t = animation.value * 2 * math.pi;
        return Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment(-0.6 + 0.15 * math.sin(t), -0.15 + 0.1 * math.cos(t)),
              child: _Glow(color: DsColors.terracotta.withValues(alpha: 0.42), size: 420),
            ),
            Align(
              alignment: Alignment(0.7 + 0.12 * math.cos(t), 0.35 + 0.1 * math.sin(t)),
              child: _Glow(color: DsColors.magenta.withValues(alpha: 0.30), size: 380),
            ),
          ],
        );
      },
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// The heartbeat: rings ripple out from the number of plans that are on.
class _PulseDial extends StatelessWidget {
  const _PulseDial({required this.animation, required this.city, required this.failed});

  final Animation<double> animation;
  final CityPulse? city;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final c = city;
    return SizedBox(
      width: 260,
      height: 260,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: CustomPaint(painter: _RipplePainter(animation))),
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: DsGradients.brand,
              boxShadow: [BoxShadow(color: DsColors.terracotta.withValues(alpha: 0.55), blurRadius: 48, spreadRadius: 2)],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (c != null && c.count > 0) ...[
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: c.count.toDouble()),
                    duration: const Duration(milliseconds: 1200),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => Text('${v.round()}', style: DsText.hero.copyWith(fontSize: 52, color: Colors.white, height: 1)),
                  ),
                  const SizedBox(height: 4),
                  Text(c.count == 1 ? 'plan ${c.scope}' : 'plans ${c.scope}', style: DsText.micro.c(Colors.white.withValues(alpha: 0.9))),
                ] else if (c != null || failed)
                  const Icon(LucideIcons.mapPin, color: Colors.white, size: 40)
                else
                  const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)),
              ],
            ),
          ),
          Positioned(
            bottom: 0,
            child: Text(
              c != null && c.count > 0 ? 'across Hyderabad' : 'Hyderabad, live',
              style: DsText.label.c(Colors.white.withValues(alpha: 0.75)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.t) : super(repaint: t);

  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t.value + i / 3) % 1;
      final r = 75 + p * 60;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFFFF8A6B).withValues(alpha: (1 - p) * 0.55);
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => false;
}

/// Real plans, drifting past slowly, so the city feels in motion.
class _PlanTicker extends StatefulWidget {
  const _PlanTicker({required this.plans});

  final List<PlanCard> plans;

  @override
  State<_PlanTicker> createState() => _PlanTickerState();
}

class _PlanTickerState extends State<_PlanTicker> with SingleTickerProviderStateMixin {
  late final AnimationController _scroll = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plans = widget.plans.take(10).toList();
    if (plans.isEmpty) return const SizedBox(height: 44);
    final chips = [for (final p in plans) _TickerChip(plan: p)];
    return SizedBox(
      height: 44,
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
          stops: [0, 0.12, 0.88, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _scroll,
            // The row holds the chips twice; sliding it half its own width loops seamlessly.
            builder: (_, child) => OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: double.infinity,
              child: FractionalTranslation(translation: Offset(-_scroll.value * 0.5, 0), child: child),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [...chips, ...chips]),
          ),
        ),
      ),
    );
  }
}

class _TickerChip extends StatelessWidget {
  const _TickerChip({required this.plan});

  final PlanCard plan;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: SizedBox(width: 30, height: 30, child: DsPhoto(plan.photo, category: plan.category)),
          ),
          const SizedBox(width: 8),
          Text(ExploreFormat.time(plan.startsAt.toLocal()), style: DsText.micro.c(const Color(0xFFFFB199))),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.labelSm.c(Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _SwipeCue extends StatelessWidget {
  const _SwipeCue({required this.animation, required this.onTap});

  final Animation<double> animation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
        child: Column(
          children: [
            AnimatedBuilder(
              animation: animation,
              builder: (_, child) =>
                  Transform.translate(offset: Offset(0, -8 * math.sin(animation.value * 2 * math.pi).abs()), child: child),
              child: const Icon(LucideIcons.chevronsUp, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text('Swipe up to explore', style: DsText.label.c(Colors.white)),
            const SizedBox(height: 4),
            Text('No account needed to look around', style: DsText.caption.c(Colors.white.withValues(alpha: 0.6))),
          ],
        ),
      ),
    );
  }
}
