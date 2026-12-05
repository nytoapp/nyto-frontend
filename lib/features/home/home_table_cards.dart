import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/home/home_lanes.dart';

/// Icon that goes with each table type badge.
IconData tableTypeIcon(NytoTableType type) => switch (type) {
      NytoTableType.weekly => Icons.restaurant_rounded,
      NytoTableType.womenLed => Icons.spa_rounded,
      NytoTableType.couples => Icons.wine_bar_rounded,
      NytoTableType.singles => Icons.local_bar_rounded,
    };

String _seatsLeftLabel(UpcomingTable t) {
  if (t.seatsLeft <= 0) return 'Full';
  if (t.tableType == NytoTableType.couples) {
    final couples = t.seatsLeft ~/ 2;
    return couples == 1 ? '1 couple spot left' : '$couples couple spots left';
  }
  return t.seatsLeft == 1 ? '1 seat left' : '${t.seatsLeft} seats left';
}

/// Area, unless the venue name already says it ("SkyGarden Madhapur").
String? _areaIfNew(UpcomingTable t) {
  final v = t.venueName?.toLowerCase() ?? "";
  if (t.area.isEmpty || v.contains(t.area.toLowerCase())) return null;
  return t.area;
}

// ═══════════════════════════════════════════════════════════════════════════
// Featured — cinematic dark card for the very next open table
// ═══════════════════════════════════════════════════════════════════════════

class FeaturedTableCard extends StatelessWidget {
  const FeaturedTableCard({super.key, required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final venue = t.venueName;
    final full = t.seatsLeft <= 0;

    return Semantics(
      button: true,
      label: 'Next up. ${t.tableTypeLabel} table, ${t.fullDateLabel}, '
          '${NytoFormat.time(t.timeLabel)}, ${venue ?? t.area}. '
          '${NytoFormat.inr(t.priceInr)} per seat. ${_seatsLeftLabel(t)}.',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            gradient: NytoGradients.cinematic,
            borderRadius: BorderRadius.circular(NytoRadius.hero),
            boxShadow: NytoShadow.hero,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NytoRadius.hero),
            child: Stack(
              children: [
                // Soft light falling across the top right — depth, not decor.
                Positioned(
                  top: -80,
                  right: -60,
                  child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          NytoColors.ctaSoft.withValues(alpha: 0.35),
                          NytoColors.ctaSoft.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          NytoTag(
                            'Next up · ${t.tableTypeLabel}',
                            tone: NytoTagTone.onDark,
                            icon: tableTypeIcon(t.tableType),
                          ),
                          const Spacer(),
                          Text(
                            t.paymentTypeLabel,
                            style: NytoText.caption.copyWith(
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        '${t.weekday}, ${t.dateLabel}',
                        style: NytoText.title1.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 6),
                      if (venue != null && venue.isNotEmpty) ...[
                        Text(
                          venue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NytoText.bodyStrong.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        [
                          '${t.mealLabel} · ${NytoFormat.time(t.timeLabel)}',
                          if (venue == null || venue.isEmpty) t.area
                          else if (_areaIfNew(t) != null) _areaIfNew(t)!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NytoText.footnote.copyWith(
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      if (t.vibeCopy != null && t.vibeCopy!.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          '“${t.vibeCopy}”',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: NytoText.body.copyWith(
                            fontStyle: FontStyle.italic,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Container(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              NytoSeatDots(
                                capacity: t.capacity,
                                taken: t.seatsTaken,
                                onDark: true,
                                size: 9,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _seatsLeftLabel(t),
                                style: NytoText.caption.copyWith(
                                  color: Colors.white.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                            decoration: BoxDecoration(
                              color: full ? Colors.white.withValues(alpha: 0.2) : Colors.white,
                              borderRadius:
                                  BorderRadius.circular(NytoRadius.pill),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  NytoFormat.inr(t.priceInr),
                                  style: NytoText.bodyStrong.copyWith(
                                    color: full ? Colors.white : NytoColors.headline,
                                  ),
                                ),
                                Text(
                                  ' / seat',
                                  style: NytoText.caption.copyWith(
                                    color: full ? Colors.white70 : NytoColors.subtext,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                  color: full ? Colors.white : NytoColors.headline,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Open table row — date tile, details, price
// ═══════════════════════════════════════════════════════════════════════════

class OpenTableCard extends StatelessWidget {
  const OpenTableCard({super.key, required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final parts = t.dateLabel.trim().split(RegExp(r'\s+'));
    final day = parts.isNotEmpty ? parts.first : '';
    final month = parts.length > 1 ? parts[1].toUpperCase() : '';
    final full = t.seatsLeft <= 0;
    final closed = !t.bookable;
    final title = (t.venueName?.isNotEmpty ?? false) ? t.venueName! : '${t.mealLabel} table';

    return Semantics(
      button: true,
      label: '${t.tableTypeLabel} table. $title, ${t.area}. '
          '${t.fullDateLabel} at ${NytoFormat.time(t.timeLabel)}. '
          '${NytoFormat.inr(t.priceInr)} per seat. ${_seatsLeftLabel(t)}.',
      excludeSemantics: true,
      child: NytoCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Opacity(
          opacity: full || closed ? 0.6 : 1,
          child: Row(
            children: [
              _DateTile(weekday: t.weekday, day: day, month: month),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.headline.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        NytoFormat.time(t.timeLabel),
                        if (t.venueName?.isNotEmpty != true) t.area
                        else _areaIfNew(t) ?? t.mealLabel,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.footnote,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        NytoTag(
                          t.tableTypeLabel,
                          icon: tableTypeIcon(t.tableType),
                          dense: true,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            closed ? 'Booking closed' : _seatsLeftLabel(t),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.caption.copyWith(
                              color: full || closed
                                  ? NytoColors.muted
                                  : t.seatsLeft <= 2
                                      ? NytoColors.ctaDeep
                                      : NytoColors.subtext,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(NytoFormat.inr(t.priceInr), style: NytoText.figure.copyWith(fontSize: 20)),
                  const SizedBox(height: 2),
                  Text('per seat', style: NytoText.caption),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.weekday,
    required this.day,
    required this.month,
  });

  final String weekday;
  final String day;
  final String month;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 70,
      decoration: BoxDecoration(
        color: NytoColors.surfaceSoft,
        borderRadius: BorderRadius.circular(NytoRadius.input),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            weekday.toUpperCase(),
            style: NytoText.eyebrow.copyWith(
              fontSize: 10,
              letterSpacing: 1.2,
              color: NytoColors.cta,
            ),
          ),
          const SizedBox(height: 2),
          Text(day, style: NytoText.title2.copyWith(fontSize: 24, height: 1)),
          const SizedBox(height: 2),
          Text(
            month,
            style: NytoText.eyebrow.copyWith(fontSize: 10, letterSpacing: 1),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Instant — bookable right now
// ═══════════════════════════════════════════════════════════════════════════

class InstantTableCard extends StatelessWidget {
  const InstantTableCard({super.key, required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final lastChance = t.seatsLeft <= 2;
    return SizedBox(
      width: 220,
      child: Semantics(
        button: true,
        label: 'Instant. ${t.fullDateLabel}, ${NytoFormat.time(t.timeLabel)}, '
            '${t.venueName ?? t.area}. ${NytoFormat.inr(t.priceInr)} per seat. '
            '${_seatsLeftLabel(t)}.',
        excludeSemantics: true,
        child: NytoCard(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const NytoTag(
                    'Instant',
                    tone: NytoTagTone.accent,
                    icon: Icons.bolt_rounded,
                    dense: true,
                  ),
                  const Spacer(),
                  Icon(
                    tableTypeIcon(t.tableType),
                    size: 16,
                    color: NytoColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${t.weekday}, ${t.dateLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.title3,
              ),
              const SizedBox(height: 4),
              Text(
                [
                  NytoFormat.time(t.timeLabel),
                  if (t.venueName?.isNotEmpty ?? false) t.venueName! else t.area,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.footnote,
              ),
              const SizedBox(height: 14),
              Text(
                lastChance
                    ? 'Last chance — ${_seatsLeftLabel(t).toLowerCase()}.'
                    : _seatsLeftLabel(t),
                style: NytoText.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: lastChance ? NytoColors.ctaDeep : NytoColors.subtext,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(NytoFormat.inr(t.priceInr), style: NytoText.figure.copyWith(fontSize: 20)),
                  const Spacer(),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: NytoColors.primaryCta,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Coming up — locked until booking opens, with a live countdown
// ═══════════════════════════════════════════════════════════════════════════

class ComingUpTableCard extends StatefulWidget {
  const ComingUpTableCard({super.key, required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  State<ComingUpTableCard> createState() => _ComingUpTableCardState();
}

class _ComingUpTableCardState extends State<ComingUpTableCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.table;
    final opens = opensInLabel(t.bookingOpensAt);
    return SizedBox(
      width: 196,
      child: Semantics(
        button: true,
        label: '${t.tableTypeLabel} table, ${t.fullDateLabel}. Locked. $opens.',
        excludeSemantics: true,
        child: NytoCard(
          onTap: widget.onTap,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    t.weekday.toUpperCase(),
                    style: NytoText.eyebrow.copyWith(color: NytoColors.cta),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.lock_clock_outlined,
                    size: 18,
                    color: NytoColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(t.dateLabel, style: NytoText.title2.copyWith(fontSize: 24)),
              const SizedBox(height: 4),
              Text(
                '${t.mealLabel} · ${NytoFormat.time(t.timeLabel)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.footnote.copyWith(color: NytoColors.headline),
              ),
              Text(
                (t.venueName?.isNotEmpty ?? false) ? t.venueName! : t.area,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.footnote,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Flexible(
                    child: NytoTag(
                      opens,
                      tone: NytoTagTone.accent,
                      dense: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Loading skeleton — mirrors the real layout so nothing jumps
// ═══════════════════════════════════════════════════════════════════════════

class HomeTablesSkeleton extends StatelessWidget {
  const HomeTablesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSkeleton(width: 140, height: 22),
        const SizedBox(height: NytoSpace.md),
        const NytoSkeleton(height: 260, radius: NytoRadius.hero),
        const SizedBox(height: NytoSpace.xl),
        for (var i = 0; i < 3; i++) ...[
          const NytoSkeleton(height: 98, radius: NytoRadius.card),
          const SizedBox(height: NytoSpace.sm),
        ],
      ],
    );
  }
}
