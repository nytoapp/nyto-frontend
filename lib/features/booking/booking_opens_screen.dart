import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';

/// Locked table: booking unlocks on a schedule (Thu 09:00 IST for weekend
/// nights, three days ahead for weekdays). Shows a calm countdown and, once
/// it reaches zero, lets the guest go straight on to reserve.
///
/// Pops with `true` when the guest taps "Reserve a seat" after opening.
class BookingOpensScreen extends StatefulWidget {
  const BookingOpensScreen({super.key, required this.table});

  final UpcomingTable table;

  @override
  State<BookingOpensScreen> createState() => _BookingOpensScreenState();
}

class _BookingOpensScreenState extends State<BookingOpensScreen> {
  Timer? _timer;
  Duration _left = Duration.zero;

  DateTime? get _opens => widget.table.bookingOpensAt;
  bool get _isOpen => _opens != null && _left == Duration.zero;

  @override
  void initState() {
    super.initState();
    _left = _compute();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Duration _compute() {
    final opens = _opens;
    if (opens == null) return Duration.zero;
    final diff = opens.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  void _tick() {
    if (!mounted) return;
    final next = _compute();
    setState(() => _left = next);
    if (next == Duration.zero) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _opensLabel {
    final opens = _opens;
    if (opens == null) return 'Opening time to be announced';
    final local = opens.toLocal();
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
    );
    return '${NytoFormat.dayDate(local)} at $time';
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.table;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final venue = (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : t.area;

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter - 2,
                NytoSpace.xxs,
                NytoSpace.gutter,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: NytoBackButton(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.gutter,
                  NytoSpace.md,
                  NytoSpace.gutter,
                  NytoSpace.xl,
                ),
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: NytoScreenTitle(
                      key: ValueKey(_isOpen),
                      eyebrow: _isOpen ? 'Booking is open' : 'Opens soon',
                      title: _isOpen ? 'Seats are open.' : 'Not open yet.',
                      subtitle: _isOpen
                          ? 'Go ahead and pick your seat.'
                          : 'Seats unlock on a schedule, so everyone gets '
                              'a fair shot.',
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  _CountdownCard(
                    left: _left,
                    open: _isOpen,
                    unknown: _opens == null,
                    opensLabel: _opensLabel,
                  ),
                  const SizedBox(height: NytoSpace.lg),
                  NytoCard(
                    padding: const EdgeInsets.all(NytoSpace.md),
                    child: Column(
                      children: [
                        NytoInfoRow(
                          icon: Icons.place_outlined,
                          label: 'Where',
                          value: NytoFormat.venueArea(venue, t.area).replaceAll(' · ', ', '),
                        ),
                        const SizedBox(height: NytoSpace.sm),
                        const NytoDivider(indent: 50),
                        const SizedBox(height: NytoSpace.sm),
                        NytoInfoRow(
                          icon: Icons.event_rounded,
                          label: 'When',
                          value: '${t.fullDateLabel} · '
                              '${NytoFormat.time(t.timeLabel)}',
                        ),
                        const SizedBox(height: NytoSpace.sm),
                        const NytoDivider(indent: 50),
                        const SizedBox(height: NytoSpace.sm),
                        NytoInfoRow(
                          icon: Icons.event_seat_outlined,
                          label: 'Seats',
                          value: '${t.seatsLeft.clamp(0, t.capacity)} of '
                              '${t.capacity} open · '
                              '${NytoFormat.inr(t.priceInr)} each',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: NytoSpace.lg),
                  Text(
                    'Weekend nights usually open on Thursday at 9:00 AM. '
                    'Weekday nights open three days before, at 9:00 AM.',
                    style: NytoText.footnote,
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                NytoSpace.gutter,
                NytoSpace.sm,
                NytoSpace.gutter,
                NytoSpace.sm + (bottom > 0 ? bottom : NytoSpace.xs),
              ),
              decoration: const BoxDecoration(
                color: NytoColors.surfaceElevated,
                border: Border(top: BorderSide(color: NytoColors.border)),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _isOpen
                    ? NytoButton(
                        key: const ValueKey('reserve'),
                        label: 'Reserve a seat',
                        onPressed: () => Navigator.of(context).pop(true),
                      )
                    : NytoButton.secondary(
                        key: const ValueKey('back'),
                        label: 'Back to the table',
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountdownCard extends StatelessWidget {
  const _CountdownCard({
    required this.left,
    required this.open,
    required this.unknown,
    required this.opensLabel,
  });

  final Duration left;
  final bool open;
  final bool unknown;
  final String opensLabel;

  @override
  Widget build(BuildContext context) {
    final units = <(String, int)>[
      if (left.inDays > 0) ('days', left.inDays),
      ('hrs', left.inHours % 24),
      ('min', left.inMinutes % 60),
      if (left.inDays == 0) ('sec', left.inSeconds % 60),
    ];
    final white70 = Colors.white.withValues(alpha: 0.7);

    final semantic = unknown
        ? 'Opening time to be announced.'
        : open
            ? 'Booking is open.'
            : 'Booking opens in ${units.map((u) => '${u.$2} ${u.$1}').join(', ')}. '
                'Opens $opensLabel.';

    return Semantics(
      label: semantic,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(NytoSpace.lg),
        decoration: BoxDecoration(
          gradient: NytoGradients.cinematic,
          borderRadius: BorderRadius.circular(NytoRadius.hero),
          boxShadow: NytoShadow.hero,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  open ? Icons.lock_open_rounded : Icons.lock_clock_outlined,
                  size: 16,
                  color: white70,
                ),
                const SizedBox(width: 6),
                Text(
                  open ? 'OPEN NOW' : 'OPENS IN',
                  style: NytoText.eyebrow.copyWith(color: white70),
                ),
              ],
            ),
            const SizedBox(height: NytoSpace.md),
            if (unknown)
              Text(
                'To be announced',
                style: NytoText.title2.copyWith(color: Colors.white),
              )
            else if (open)
              Text(
                'Now',
                style: NytoText.display.copyWith(color: Colors.white),
              )
            else
              Row(
                children: [
                  for (var i = 0; i < units.length; i++) ...[
                    if (i > 0) const SizedBox(width: NytoSpace.xs),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: NytoSpace.sm,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(NytoRadius.sm),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              units[i].$2.toString().padLeft(2, '0'),
                              style: NytoText.code.copyWith(
                                fontSize: 26,
                                letterSpacing: 1,
                                color: Colors.white,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              units[i].$1,
                              style: NytoText.caption.copyWith(color: white70),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            if (!unknown) ...[
              const SizedBox(height: NytoSpace.md),
              Text(
                open ? 'Opened $opensLabel' : opensLabel,
                style: NytoText.footnote.copyWith(color: white70),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
