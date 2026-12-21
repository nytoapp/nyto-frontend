import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';

/// Profile's "Plan passport": a deep, document-like card with every plan the
/// member showed up for as an ink stamp, plus their streak, the
/// neighbourhoods they've been to and the people they've met.
class PlanPassportCard extends StatelessWidget {
  const PlanPassportCard({super.key, required this.name, required this.passport, required this.stats});

  final String? name;

  /// Null while loading.
  final PlanPassport? passport;
  final ProfileStats? stats;

  static const _paper = Color(0xFF1E1530);
  static const _paperDeep = Color(0xFF120C1F);
  static const _gold = Color(0xFFE8C77A);

  @override
  Widget build(BuildContext context) {
    final p = passport;
    final stamps = p?.stamps ?? const <PassportStamp>[];
    return Semantics(
      container: true,
      label: 'Plan passport, ${stamps.length} stamps',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DsRadius.lg + 4),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_paper, _paperDeep]),
          ),
          child: Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _Guilloche())),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('NYTO · PLAN PASSPORT', style: DsText.eyebrow.c(_gold)),
                        const Spacer(),
                        const Icon(LucideIcons.globe, size: 16, color: _gold),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(name ?? 'Your passport', style: DsText.title1.c(Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('Hyderabad', style: DsText.caption.c(Colors.white.withValues(alpha: 0.6))),
                    const SizedBox(height: 16),
                    _Figures(passport: p, stats: stats),
                    const SizedBox(height: 18),
                    if (p == null) const _StampsLoading() else if (stamps.isEmpty) const _FirstStamp() else _StampRow(stamps: stamps),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.passport, required this.stats});

  final PlanPassport? passport;
  final ProfileStats? stats;

  @override
  Widget build(BuildContext context) {
    final p = passport;
    return Row(
      children: [
        Expanded(
          child: _Figure(value: p?.stamps.length, label: 'Stamps'),
        ),
        _divider(),
        Expanded(
          child: _Figure(value: stats?.streak, label: 'Streak', icon: LucideIcons.flame),
        ),
        _divider(),
        Expanded(
          child: _Figure(value: p?.areas.length, label: 'Places'),
        ),
        _divider(),
        Expanded(
          child: _Figure(value: p?.peopleMet, label: 'People met', initials: p?.metInitials ?? const []),
        ),
      ],
    );
  }

  static Widget _divider() => Container(width: 1, height: 34, color: Colors.white.withValues(alpha: 0.12));
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.icon, this.initials = const []});

  final int? value;
  final String label;
  final IconData? icon;
  final List<String> initials;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null && (v ?? 0) > 0) ...[Icon(icon, size: 15, color: DsColors.terracotta), const SizedBox(width: 3)],
            v == null
                ? const SizedBox(width: 18, height: 22)
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: v.toDouble()),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, x, __) => Text('${x.round()}', style: DsText.title2.c(Colors.white)),
                  ),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: DsText.micro.c(Colors.white.withValues(alpha: 0.6)), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

/// The stamps, newest first, each pressed at a slight angle like real ink.
class _StampRow extends StatelessWidget {
  const _StampRow({required this.stamps});

  final List<PassportStamp> stamps;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: stamps.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) => _Stamp(stamp: stamps[i], index: i),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.stamp, required this.index});

  final PassportStamp stamp;
  final int index;

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final c = DsCategoryApi.fromApi(stamp.category);
    // Same tilt every time for the same plan, different across plans.
    final tilt = ((stamp.id.hashCode % 15) - 7) * math.pi / 180;
    final d = stamp.startsAt;
    final ink = Color.lerp(c.color, Colors.white, 0.25)!;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.25, end: 1),
      duration: Duration(milliseconds: 420 + 70 * math.min(index, 6)),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Opacity(
        opacity: (2 - scale * 1.2).clamp(0.0, 1.0),
        child: Transform.scale(scale: scale, child: child),
      ),
      child: Semantics(
        label: '${stamp.title}, ${d.day} ${_months[d.month - 1]} ${d.year}${stamp.area == null ? '' : ', ${stamp.area}'}',
        excludeSemantics: true,
        child: Transform.rotate(
          angle: tilt,
          child: SizedBox(
            width: 104,
            height: 104,
            child: CustomPaint(
              painter: _StampRing(ink),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(c.icon, size: 18, color: ink),
                    const SizedBox(height: 3),
                    Text(
                      '${d.day} ${_months[d.month - 1]}',
                      style: DsText.label.copyWith(color: ink, fontWeight: FontWeight.w800, letterSpacing: 1),
                    ),
                    Text(
                      (stamp.area ?? 'Hyderabad').toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: DsText.micro.copyWith(color: ink.withValues(alpha: 0.85), fontSize: 8.5, letterSpacing: 0.8),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Double ink ring with a dashed inner edge, like a rubber stamp.
class _StampRing extends CustomPainter {
  const _StampRing(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 3;
    final outer = Paint()
      ..color = ink.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(c, r, outer);
    final dash = Paint()
      ..color = ink.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    const n = 36;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - 6), a, math.pi / n, false, dash);
    }
  }

  @override
  bool shouldRepaint(_StampRing old) => old.ink != ink;
}

class _FirstStamp extends StatelessWidget {
  const _FirstStamp();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 84,
          height: 84,
          child: CustomPaint(
            painter: _StampRing(Colors.white.withValues(alpha: 0.35)),
            child: Icon(LucideIcons.plus, color: Colors.white.withValues(alpha: 0.5)),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your first stamp is one plan away',
                style: DsText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Check in at any plan and it lands here, with the date and the place.',
                style: DsText.caption.c(Colors.white.withValues(alpha: 0.65)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StampsLoading extends StatelessWidget {
  const _StampsLoading();

  @override
  Widget build(BuildContext context) => const SizedBox(height: 84);
}

/// Fine security-print lines across the card, like a real passport page.
class _Guilloche extends CustomPainter {
  const _Guilloche();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE8C77A).withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var k = 0; k < 9; k++) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x += 4) {
        final y = size.height * (0.1 + k * 0.1) + math.sin(x / 26 + k * 0.8) * 9 + math.sin(x / 61) * 6;
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_Guilloche old) => false;
}
