import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Layout (pure, unit-tested)
// ─────────────────────────────────────────────────────────────────────────────

/// The day as a route: plans in start order, one stop each, and where "now"
/// falls between them.
@immutable
class TimelineLayout {
  const TimelineLayout({required this.plans, required this.dayLabel, required this.nowIndex});

  /// The plans, earliest first, each once.
  final List<PlanCard> plans;

  /// "Today" or "Tomorrow".
  final String dayLabel;

  /// Today only: the index of the first plan that has not started yet, where
  /// the "Now" stop goes (plans.length when everything left is live). Null
  /// for tomorrow.
  final int? nowIndex;

  bool get isEmpty => plans.isEmpty;

  /// Today's plans from now on. From 10 pm, or when nothing is left today,
  /// tomorrow's instead. Plans that started within the last hour stay on as
  /// live.
  static TimelineLayout build(Iterable<PlanCard> plans, DateTime now) {
    final list = plans.toList();
    if (now.hour < 22) {
      final today = _on(list, now, DateTime(now.year, now.month, now.day));
      if (today.isNotEmpty) {
        final next = today.indexWhere((p) => p.startsAt.toLocal().isAfter(now));
        return TimelineLayout(plans: today, dayLabel: 'Today', nowIndex: next == -1 ? today.length : next);
      }
    }
    return TimelineLayout(plans: _on(list, now, DateTime(now.year, now.month, now.day + 1)), dayLabel: 'Tomorrow', nowIndex: null);
  }

  static List<PlanCard> _on(List<PlanCard> plans, DateTime now, DateTime day) {
    final seen = <String>{};
    final earliest = now.subtract(const Duration(hours: 1));
    return [
      for (final p in plans)
        if (_sameDay(p.startsAt.toLocal(), day) && p.startsAt.toLocal().isAfter(earliest) && seen.add(p.id)) p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  static bool _sameDay(DateTime t, DateTime d) => t.year == d.year && t.month == d.month && t.day == d.day;
}

/// "in 40 min", "in 2 h 10 min", "Live now", or the clock time.
String startsIn(DateTime start, DateTime now) {
  final d = start.difference(now);
  if (d.inMinutes <= 0) return 'Live now';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 4) {
    final m = d.inMinutes % 60;
    return m == 0 ? 'in ${d.inHours} h' : 'in ${d.inHours} h $m min';
  }
  return clockTime(start);
}

String clockTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

// ─────────────────────────────────────────────────────────────────────────────
// Widget
// ─────────────────────────────────────────────────────────────────────────────

/// The day as one line you can follow with a thumb: a stop at each plan's
/// time, the plan under it, and a live "Now" stop on today's route.
class DayTimeline extends StatefulWidget {
  const DayTimeline({super.key, required this.plans, required this.onOpen});

  final List<PlanCard> plans;
  final ValueChanged<PlanCard> onOpen;

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  Timer? _tick;
  DateTime _now = DateTime.now();

  static const _stopWidth = 188.0;
  static const _nowWidth = 64.0;
  static const _railTop = 30.0;
  static const _height = 300.0;

  @override
  void initState() {
    super.initState();
    // Countdowns move on their own; a minute is the finest they show.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = TimelineLayout.build(widget.plans, _now);
    if (layout.isEmpty) return const SizedBox.shrink();
    final stops = <Widget>[];
    for (var i = 0; i <= layout.plans.length; i++) {
      if (layout.nowIndex == i) stops.add(_NowStop(pulse: _pulse, first: i == 0, last: i == layout.plans.length));
      if (i == layout.plans.length) break;
      final p = layout.plans[i];
      final isFirst = i == 0 && layout.nowIndex != 0;
      final isLast = i == layout.plans.length - 1 && layout.nowIndex != layout.plans.length;
      // A long quiet gap after this plan reads as a dashed stretch of line.
      final quietAfter = i < layout.plans.length - 1 && layout.plans[i + 1].startsAt.difference(p.startsAt).inMinutes >= 150;
      stops.add(
        _Stop(plan: p, now: _now, pulse: _pulse, first: isFirst, last: isLast, quietAfter: quietAfter, onTap: () => widget.onOpen(p)),
      );
    }
    return SizedBox(
      height: _height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter - 6),
        physics: const BouncingScrollPhysics(),
        children: stops,
      ),
    );
  }
}

/// The rail itself: a line through the stop, dot on it, and the time above.
class _Rail extends StatelessWidget {
  const _Rail({required this.first, required this.last, required this.dashedRight, required this.dot, required this.label});

  final bool first;
  final bool last;
  final bool dashedRight;
  final Widget dot;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _DayTimelineState._railTop + 14,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 6, top: 0, child: label),
          Positioned(
            left: 0,
            right: 0,
            top: _DayTimelineState._railTop + 5,
            child: CustomPaint(
              size: const Size.fromHeight(2),
              painter: _LinePainter(first: first, last: last, dashedRight: dashedRight),
            ),
          ),
          Positioned(left: 6, top: _DayTimelineState._railTop, child: dot),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.first, required this.last, required this.dashedRight});

  final bool first;
  final bool last;
  final bool dashedRight;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = DsColors.borderStrong
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dotX = 12.0;
    final y = size.height / 2;
    if (!first) canvas.drawLine(Offset(0, y), Offset(dotX, y), p);
    if (last) return;
    if (!dashedRight) {
      canvas.drawLine(Offset(dotX, y), Offset(size.width, y), p);
      return;
    }
    for (var x = dotX + 8; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.first != first || old.last != last || old.dashedRight != dashedRight;
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.plan,
    required this.now,
    required this.pulse,
    required this.first,
    required this.last,
    required this.quietAfter,
    required this.onTap,
  });

  final PlanCard plan;
  final DateTime now;
  final Animation<double> pulse;
  final bool first;
  final bool last;
  final bool quietAfter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final start = plan.startsAt.toLocal();
    final mins = start.difference(now).inMinutes;
    final live = mins <= 0;
    final soon = mins <= 90;
    final left = plan.spotsLeft;
    return SizedBox(
      width: _DayTimelineState._stopWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Rail(
            first: first,
            last: last,
            dashedRight: quietAfter,
            label: Text(clockTime(start), style: DsText.labelSm.c(soon ? DsColors.terracotta : DsColors.ink)),
            dot: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: soon ? DsColors.terracotta : DsColors.card,
                border: Border.all(color: soon ? DsColors.terracotta : DsColors.ink, width: 2.5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Semantics(
              button: true,
              label: '${plan.title}, ${startsIn(start, now)}',
              excludeSemantics: true,
              child: NytoPressable(
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(DsRadius.lg),
                      child: SizedBox(
                        height: 136,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DsPhoto(plan.photo, category: plan.category),
                            if (soon)
                              Positioned(
                                left: 8,
                                top: 8,
                                child: _Chip(pulse: pulse, text: live ? 'Live now' : startsIn(start, now), color: DsColors.terracotta),
                              ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(DsRadius.pill),
                                ),
                                child: Text(ExploreFormat.price(plan), style: DsText.micro.c(DsColors.ink)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      plan.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.headline.copyWith(fontSize: 15, height: 1.25),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      left > 0 && left <= 3
                          ? '${plan.area ?? plan.city} · ${left == 1 ? '1 spot left' : '$left spots left'}'
                          : (plan.area ?? plan.city),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.caption.c(left > 0 && left <= 3 ? DsColors.amberDeep : DsColors.muted),
                    ),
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

class _Chip extends StatelessWidget {
  const _Chip({required this.pulse, required this.text, required this.color});

  final Animation<double> pulse;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(DsRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, _) => Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.45 + 0.55 * (1 - pulse.value)),
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(text, style: DsText.micro.c(Colors.white)),
        ],
      ),
    );
  }
}

/// Where you are in the day: a pulsing stop between what's on and what's next.
class _NowStop extends StatelessWidget {
  const _NowStop({required this.pulse, required this.first, required this.last});

  final Animation<double> pulse;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _DayTimelineState._nowWidth,
      child: Align(
        alignment: Alignment.topLeft,
        child: _Rail(
          first: first,
          last: last,
          dashedRight: false,
          label: Text('Now', style: DsText.labelSm.c(DsColors.terracotta)),
          dot: AnimatedBuilder(
            animation: pulse,
            builder: (_, _) => Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: DsGradients.brand,
                boxShadow: [
                  BoxShadow(
                    color: DsColors.terracotta.withValues(alpha: 0.5 * (1 - pulse.value)),
                    blurRadius: 2,
                    spreadRadius: 10 * pulse.value,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
