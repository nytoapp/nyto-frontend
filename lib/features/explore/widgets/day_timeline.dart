import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Layout (pure, unit-tested)
// ─────────────────────────────────────────────────────────────────────────────

/// Where each plan sits on the day strip: its x on the hour track and the
/// lane it takes so cards never overlap.
@immutable
class TimelineSlot {
  const TimelineSlot(this.plan, this.x, this.lane);

  final PlanCard plan;
  final double x;
  final int lane;
}

/// The day strip: an hour track from [start] to [end], with plans pinned to
/// their start times in up to [maxLanes] lanes.
@immutable
class TimelineLayout {
  const TimelineLayout({required this.start, required this.end, required this.slots, required this.lanes, required this.dayLabel});

  static const hourWidth = 124.0;
  static const cardWidth = 172.0;
  static const gap = 10.0;
  static const maxLanes = 2;

  /// First hour on the track (top of the hour, local time).
  final DateTime start;
  final DateTime end;
  final List<TimelineSlot> slots;
  final int lanes;

  /// "Today" or "Tomorrow".
  final String dayLabel;

  double get width => end.difference(start).inMinutes / 60 * hourWidth + cardWidth;

  double xOf(DateTime t) => t.difference(start).inMinutes / 60 * hourWidth;

  bool get isEmpty => slots.isEmpty;

  /// Today's plans from now on. From 10 pm, or when nothing is left today,
  /// tomorrow's day instead. Plans that started within the last hour stay on
  /// as "live".
  static TimelineLayout build(Iterable<PlanCard> plans, DateTime now) {
    final list = plans.toList();
    if (now.hour < 22) {
      final today = _layout(list, now, DateTime(now.year, now.month, now.day), tomorrow: false);
      if (!today.isEmpty) return today;
    }
    return _layout(list, now, DateTime(now.year, now.month, now.day + 1), tomorrow: true);
  }

  static TimelineLayout _layout(List<PlanCard> plans, DateTime now, DateTime day, {required bool tomorrow}) {
    bool onDay(DateTime t) => t.year == day.year && t.month == day.month && t.day == day.day;

    final seen = <String>{};
    final today = [
      for (final p in plans)
        if (seen.add(p.id) && onDay(p.startsAt.toLocal()) && p.startsAt.toLocal().isAfter(now.subtract(const Duration(hours: 1)))) p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    // Track starts at the earlier of "now" and the first plan, on the hour.
    var from = tomorrow ? DateTime(day.year, day.month, day.day, 6) : DateTime(now.year, now.month, now.day, now.hour);
    if (today.isNotEmpty) {
      final first = today.first.startsAt.toLocal();
      final firstHour = DateTime(first.year, first.month, first.day, first.hour);
      if (firstHour.isBefore(from)) from = firstHour;
    }
    var to = DateTime(day.year, day.month, day.day, 23);
    if (!to.isAfter(from)) to = from.add(const Duration(hours: 1));

    // Greedy lanes: each card takes the first lane that is free by its x.
    final laneEnds = <double>[];
    final slots = <TimelineSlot>[];
    for (final p in today) {
      final x = p.startsAt.toLocal().difference(from).inMinutes / 60 * hourWidth;
      var lane = laneEnds.indexWhere((end) => end + gap <= x);
      if (lane == -1 && laneEnds.length < maxLanes) {
        lane = laneEnds.length;
        laneEnds.add(double.negativeInfinity);
      }
      if (lane == -1) {
        // Busy hour: tuck into whichever lane frees up first.
        lane = laneEnds.indexOf(laneEnds.reduce(math.min));
      }
      final placed = math.max(x, laneEnds[lane] + gap);
      laneEnds[lane] = placed + cardWidth;
      slots.add(TimelineSlot(p, placed, lane));
    }
    return TimelineLayout(
      start: from,
      end: to,
      slots: slots,
      lanes: math.max(1, laneEnds.length),
      dayLabel: tomorrow ? 'Tomorrow' : 'Today',
    );
  }
}

/// "in 40 min", "in 2 h 10 min", "live now", or the clock time.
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

/// The day, hour by hour: plans pinned where they happen, a glowing "now"
/// line, and live countdowns on whatever is about to start.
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

  static const _laneHeight = 78.0;
  static const _trackHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    final layout = TimelineLayout.build(widget.plans, _now);
    if (layout.isEmpty) return const SizedBox.shrink();
    final height = _trackHeight + layout.lanes * (_laneHeight + 8) + 4;
    final nowX = layout.dayLabel == 'Today' ? layout.xOf(_now) : null;

    return SizedBox(
      height: height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
        clipBehavior: Clip.none,
        child: SizedBox(
          width: layout.width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _TrackPainter(layout, trackHeight: _trackHeight)),
              ),
              for (var h = layout.start; !h.isAfter(layout.end); h = h.add(const Duration(hours: 1)))
                Positioned(
                  left: layout.xOf(h) - 1,
                  top: 0,
                  child: Text(_hourLabel(h), style: DsText.micro.c(DsColors.faint)),
                ),
              if (nowX != null)
                Positioned(
                  left: nowX - 1,
                  top: 18,
                  bottom: 0,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, __) => _NowLine(t: _pulse.value),
                  ),
                ),
              for (final s in layout.slots)
                Positioned(
                  left: s.x,
                  top: _trackHeight + s.lane * (_laneHeight + 8),
                  width: TimelineLayout.cardWidth,
                  height: _laneHeight,
                  child: _PinCard(plan: s.plan, now: _now, pulse: _pulse, onTap: () => widget.onOpen(s.plan)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _hourLabel(DateTime h) {
    if (h.hour == 12) return '12 pm';
    return h.hour < 12 ? '${h.hour == 0 ? 12 : h.hour} am' : '${h.hour - 12} pm';
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.layout, {required this.trackHeight});

  final TimelineLayout layout;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final y = trackHeight - 10;
    final line = Paint()
      ..color = DsColors.border
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, y), Offset(layout.xOf(layout.end), y), line);
    final tick = Paint()..color = DsColors.borderStrong;
    for (var h = layout.start; !h.isAfter(layout.end); h = h.add(const Duration(hours: 1))) {
      canvas.drawCircle(Offset(layout.xOf(h), y), 3, tick);
    }
    // A short stem from the track down to each pinned card.
    final stem = Paint()
      ..color = DsColors.terracotta.withValues(alpha: 0.35)
      ..strokeWidth = 1.5;
    for (final s in layout.slots) {
      final x = layout.xOf(s.plan.startsAt.toLocal());
      canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = DsColors.terracotta);
      if (s.lane == 0) canvas.drawLine(Offset(x, y), Offset(x, trackHeight), stem);
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.layout != layout;
}

class _NowLine extends StatelessWidget {
  const _NowLine({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final glow = 0.35 + 0.35 * math.sin(t * math.pi * 2).abs();
    return SizedBox(
      width: 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [DsColors.terracotta, Color(0x00E85D3F)],
                ),
                boxShadow: [BoxShadow(color: DsColors.terracotta.withValues(alpha: glow), blurRadius: 8)],
              ),
            ),
          ),
          Positioned(
            top: -10,
            left: -18,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(gradient: DsGradients.brand, borderRadius: BorderRadius.circular(DsRadius.pill)),
              child: Text(
                'Now',
                style: DsText.micro.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinCard extends StatelessWidget {
  const _PinCard({required this.plan, required this.now, required this.pulse, required this.onTap});

  final PlanCard plan;
  final DateTime now;
  final Animation<double> pulse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final start = plan.startsAt.toLocal();
    final soon = start.difference(now).inMinutes <= 90;
    final left = plan.spotsLeft;
    return Semantics(
      button: true,
      label: '${plan.title}, ${startsIn(start, now)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: soon ? DsColors.terracotta.withValues(alpha: 0.5) : DsColors.border),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(DsRadius.md),
                child: SizedBox(
                  width: 54,
                  height: double.infinity,
                  child: DsPhoto(plan.photo, category: plan.category),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      plan.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.label.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (soon)
                          AnimatedBuilder(
                            animation: pulse,
                            builder: (_, __) => Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: DsColors.terracotta.withValues(alpha: 0.4 + 0.6 * (1 - pulse.value)),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        Flexible(
                          child: Text(
                            soon ? startsIn(start, now) : clockTime(start),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.micro.copyWith(fontWeight: FontWeight.w700, color: soon ? DsColors.terracotta : DsColors.muted),
                          ),
                        ),
                      ],
                    ),
                    if (left > 0 && left <= 3) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(LucideIcons.flame, size: 11, color: DsColors.amberDeep),
                          const SizedBox(width: 3),
                          Text(left == 1 ? '1 spot left' : '$left spots left', style: DsText.micro.c(DsColors.amberDeep)),
                        ],
                      ),
                    ],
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
