import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';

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

/// What the headline cycles through: real kinds of plans, any time of day.
const openingWords = ['padel partner.', 'brunch crew.', 'chess rival.', 'sunrise run.', 'founders’ lunch.', 'film club.', 'chai circle.'];

/// First screen for anyone not signed in: Hyderabad's plans, alive.
///
/// A slow wall of real plan photos, the ring mark, a headline whose last
/// words keep changing, and two ways in. Light or dark, the guest's choice.
class LiveCityOpening extends StatefulWidget {
  const LiveCityOpening({super.key, this.repository});

  final ExploreRepository? repository;

  @override
  State<LiveCityOpening> createState() => _LiveCityOpeningState();
}

class _LiveCityOpeningState extends State<LiveCityOpening> with TickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();
  Timer? _wordTimer;
  int _word = 0;
  CityPulse? _city;
  double _drag = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _wordTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (mounted) setState(() => _word = (_word + 1) % openingWords.length);
    });
  }

  Future<void> _load() async {
    try {
      final feed = await (widget.repository ?? exploreRepository).feed(city: LocationPrefs.launchCity);
      if (mounted) setState(() => _city = CityPulse.from(feed, DateTime.now()));
    } catch (_) {
      // Offline: the wall falls back to category photos and the counts hide.
    }
  }

  /// The sun/moon button is the app-wide switch: everything after this
  /// screen opens in the same mode.
  Future<void> _toggleTheme() async {
    HapticFeedback.selectionClick();
    await DsMode.toggle();
  }

  bool get _dark => DsMode.isDark;

  @override
  void dispose() {
    _wordTimer?.cancel();
    _drift.dispose();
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

  Future<void> _host() async {
    final ok = await requireMember(context, face: JoinFace.host);
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    _leaving = true;
    unawaited(nav.pushReplacement(_riseRoute(const HomeScreen())));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (nav.mounted) unawaited(HostPlanScreen.open(nav.context));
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
    final t = _OpeningTheme.of(_dark);
    final pull = (-_drag / 220).clamp(0.0, 1.0);
    final city = _city;
    final photos = _wallPhotos(city?.plans ?? const []);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (_dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 420),
        color: t.ground,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _PhotoWall(photos: photos, drift: _drift),
                // The veil: lets the photos breathe at the top and hands the
                // lower half to the words. It re-tints with the theme.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 420),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [t.ground.withValues(alpha: 0.96), t.ground.withValues(alpha: 0.6), t.veilTop, t.veilMid, t.ground, t.ground],
                      stops: const [0, 0.07, 0.2, 0.4, 0.62, 1],
                    ),
                  ),
                ),
                SafeArea(
                  child: AnimatedContainer(
                    duration: _drag == 0 ? const Duration(milliseconds: 320) : Duration.zero,
                    curve: Curves.easeOutBack,
                    transform: Matrix4.translationValues(0, _drag * 0.5, 0),
                    child: Opacity(
                      opacity: 1 - pull * 0.5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 10),
                            _TopBar(theme: t, dark: _dark, onTheme: _toggleTheme, onSignIn: _signIn),
                            const Spacer(),
                            _Reveal(
                              animation: _enter,
                              start: 0.05,
                              child: _LivePill(theme: t, pulse: _pulse, city: city),
                            ),
                            const SizedBox(height: 18),
                            _Reveal(
                              animation: _enter,
                              start: 0.15,
                              child: Text('Your next', style: _headline(t.ink)),
                            ),
                            _Reveal(
                              animation: _enter,
                              start: 0.22,
                              child: _RotatingWord(word: openingWords[_word], style: _headline(Colors.white)),
                            ),
                            const SizedBox(height: 14),
                            _Reveal(
                              animation: _enter,
                              start: 0.32,
                              child: Text(
                                'Real plans, real people, all over Hyderabad.',
                                style: DsText.body.copyWith(color: t.soft, fontSize: 15.5, height: 1.5),
                              ),
                            ),
                            const SizedBox(height: 26),
                            _Reveal(
                              animation: _enter,
                              start: 0.42,
                              child: _PrimaryCta(label: 'Explore plans', onTap: _explore),
                            ),
                            const SizedBox(height: 12),
                            _Reveal(
                              animation: _enter,
                              start: 0.5,
                              child: _GhostCta(theme: t, label: 'Host a plan', icon: LucideIcons.sparkles, onTap: _host),
                            ),
                            const SizedBox(height: 10),
                            const SizedBox(height: 14),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static TextStyle _headline(Color c) => DsText.hero.copyWith(fontSize: 44, height: 1.02, letterSpacing: -1.4, color: c);

  /// Real plan photos first, then a photo per category so the wall is full
  /// even on a quiet day or offline.
  static List<String> _wallPhotos(List<PlanCard> plans) {
    final seen = <String>{};
    final out = <String>[
      for (final p in plans)
        if (seen.add(p.photo)) p.photo,
    ];
    for (final c in DsCategory.values) {
      if (c == DsCategory.all) continue;
      if (seen.add(c.fallbackPhoto)) out.add(c.fallbackPhoto);
    }
    return out;
  }
}

/// Colours for the opening in each theme.
@immutable
class _OpeningTheme {
  const _OpeningTheme({
    required this.ground,
    required this.veilTop,
    required this.veilMid,
    required this.ink,
    required this.soft,
    required this.glass,
    required this.line,
  });

  static _OpeningTheme of(bool dark) => dark ? _dark : _light;

  static const _dark = _OpeningTheme(
    ground: Color(0xFF07080C),
    veilTop: Color(0x5507080C),
    veilMid: Color(0xCC07080C),
    ink: Colors.white,
    soft: Color(0xB3FFFFFF),
    glass: Color(0x1FFFFFFF),
    line: Color(0x33FFFFFF),
  );

  static const _light = _OpeningTheme(
    ground: Color(0xFFFAF7F2),
    veilTop: Color(0x0FFAF7F2),
    veilMid: Color(0xB3FAF7F2),
    ink: Color(0xFF18181B),
    soft: Color(0xFF6B6860),
    glass: Color(0xCCFFFFFF),
    line: Color(0xFFEAE4D8),
  );

  final Color ground;
  final Color veilTop;
  final Color veilMid;
  final Color ink;
  final Color soft;
  final Color glass;
  final Color line;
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

/// Three tilted columns of plan photos, drifting in opposite directions.
class _PhotoWall extends StatelessWidget {
  const _PhotoWall({required this.photos, required this.drift});

  final List<String> photos;
  final Animation<double> drift;

  static const _tile = 168.0;
  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final cols = [
      for (var c = 0; c < 3; c++) [for (var i = 0; i < photos.length; i++) photos[(i * 3 + c * 2) % photos.length]],
    ];
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final colWidth = (box.maxWidth * 1.25 - _gap * 2) / 3;
          return OverflowBox(
            maxWidth: box.maxWidth * 1.25,
            maxHeight: box.maxHeight * 1.3,
            child: Transform.rotate(
              angle: -0.12,
              child: AnimatedBuilder(
                animation: drift,
                builder: (_, __) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var c = 0; c < 3; c++) ...[
                      if (c > 0) const SizedBox(width: _gap),
                      SizedBox(
                        width: colWidth,
                        height: box.maxHeight * 1.3,
                        child: ClipRect(
                          child: _Column(photos: cols[c], t: drift.value, up: c.isEven, offset: c * 0.33),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.photos, required this.t, required this.up, required this.offset});

  final List<String> photos;
  final double t;
  final bool up;
  final double offset;

  @override
  Widget build(BuildContext context) {
    const step = _PhotoWall._tile + _PhotoWall._gap;
    final loop = photos.length * step;
    final p = ((t + offset) % 1) * loop;
    final shift = up ? -p : p - loop;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        for (var k = 0; k < photos.length * 2 + 2; k++)
          Positioned(
            top: shift + k * step,
            left: 0,
            right: 0,
            height: _PhotoWall._tile,
            child: ClipRRect(borderRadius: BorderRadius.circular(22), child: DsPhoto(photos[k % photos.length])),
          ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.theme, required this.dark, required this.onTheme, required this.onSignIn});

  final _OpeningTheme theme;
  final bool dark;
  final VoidCallback onTheme;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Semantics(
          label: 'NYTO',
          image: true,
          child: _Badge(theme: theme, child: Image.asset('assets/brand/nyto_icon_ring_only.png', width: 26, height: 26)),
        ),
        const Spacer(),
        _Glass(
          theme: theme,
          onTap: onTheme,
          label: dark ? 'Switch to light' : 'Switch to dark',
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            transitionBuilder: (c, a) => RotationTransition(
              turns: Tween(begin: 0.6, end: 1.0).animate(a),
              child: FadeTransition(opacity: a, child: c),
            ),
            child: Icon(dark ? LucideIcons.sun : LucideIcons.moon, key: ValueKey(dark), size: 18, color: theme.ink),
          ),
        ),
        const SizedBox(width: 10),
        _Glass(
          theme: theme,
          onTap: onSignIn,
          label: 'Sign in',
          wide: true,
          child: Text('Sign in', style: DsText.labelSm.c(theme.ink)),
        ),
      ],
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.theme, required this.onTap, required this.label, required this.child, this.wide = false});

  final _OpeningTheme theme;
  final VoidCallback onTap;
  final String label;
  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DsRadius.pill),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 420),
              height: 42,
              width: wide ? null : 42,
              padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 0),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.glass,
                borderRadius: BorderRadius.circular(DsRadius.pill),
                border: Border.all(color: theme.line),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// "● 7 plans across Hyderabad this week", with a breathing dot.
class _LivePill extends StatelessWidget {
  const _LivePill({required this.theme, required this.pulse, required this.city});

  final _OpeningTheme theme;
  final Animation<double> pulse;
  final CityPulse? city;

  @override
  Widget build(BuildContext context) {
    final c = city;
    final text = c == null || c.count == 0
        ? 'Live across Hyderabad'
        : '${c.count} ${c.count == 1 ? 'plan' : 'plans'} ${c.scope} in Hyderabad';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: theme.glass,
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: Border.all(color: theme.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, __) => Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: DsColors.emerald,
                boxShadow: [
                  BoxShadow(
                    color: DsColors.emerald.withValues(alpha: 0.6 * (1 - pulse.value)),
                    spreadRadius: 6 * pulse.value,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 9),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(text, key: ValueKey(text), style: DsText.labelSm.c(theme.ink).copyWith(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

/// The changing end of the headline: rolls up, painted in the brand gradient.
class _RotatingWord extends StatelessWidget {
  const _RotatingWord({required this.word, required this.style});

  final String word;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: (style.fontSize ?? 44) * 1.18,
      width: double.infinity,
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 560),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) =>
              Stack(alignment: Alignment.centerLeft, children: [...previous, if (current != null) current]),
          transitionBuilder: (child, a) {
            final incoming = child.key == ValueKey(word);
            final slide = Tween(begin: Offset(0, incoming ? 0.9 : -0.9), end: Offset.zero).animate(a);
            return SlideTransition(
              position: slide,
              child: FadeTransition(opacity: a, child: child),
            );
          },
          child: ShaderMask(
            key: ValueKey(word),
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFF7A59), DsColors.magenta, DsColors.violet]).createShader(r),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(word, maxLines: 1, style: style),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryCta extends StatelessWidget {
  const _PrimaryCta({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            gradient: DsGradients.brand,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            boxShadow: [BoxShadow(color: DsColors.terracotta.withValues(alpha: 0.38), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label, style: DsText.button.c(Colors.white).copyWith(fontSize: 16.5)),
              const SizedBox(width: 10),
              const Icon(LucideIcons.arrowRight, size: 19, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _GhostCta extends StatelessWidget {
  const _GhostCta({required this.theme, required this.label, required this.icon, required this.onTap});

  final _OpeningTheme theme;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          height: 54,
          decoration: BoxDecoration(
            color: theme.glass,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            border: Border.all(color: theme.line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: theme.ink),
              const SizedBox(width: 9),
              Text(label, style: DsText.button.c(theme.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo's glass seat: the same frosted circle as the buttons beside it,
/// so the mark reads on any photo in either theme.
class _Badge extends StatelessWidget {
  const _Badge({required this.theme, required this.child});

  final _OpeningTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.glass,
            shape: BoxShape.circle,
            border: Border.all(color: theme.line),
          ),
          child: child,
        ),
      ),
    );
  }
}
