import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart' show NytoAmbientField;
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/booking.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/booking/booking_detail_screen.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/meetups/meetup_detail_screen.dart';
import 'package:nyto_app/features/meetups/meetup_pass_screen.dart';

/// "Your bookings" — table tickets and meetup passes for the signed-in guest,
/// loaded from `/bookings/me` and `/meetups/registrations/me`.
class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({
    super.key,
    this.embedded = false,
    this.active = false,
    this.onFindTable,
  });

  /// True as the bottom-nav Bookings tab: no back chrome, Home paints the
  /// ground, and the list clears the floating nav.
  final bool embedded;

  /// When used as a tab, reload whenever this becomes the selected tab.
  final bool active;

  /// Takes the guest to Home's tables. When null, Home is rebuilt on tab 0.
  final VoidCallback? onFindTable;

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

enum _Lane { upcoming, past, meetups }

/// A table booking plus the ledger/hold fields the domain model drops.
class _TableRow {
  const _TableRow(this.booking, this.extras);

  final BookingSummary booking;
  final BookingExtras extras;

  BookingPhase get phase => bookingPhaseOf(booking, extras);
  DateTime? get startsAt => booking.table?.startsAt;
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  List<_TableRow> _bookings = const [];
  List<MeetupRegistrationRow> _meetups = const [];
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  _Lane _lane = _Lane.upcoming;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MyBookingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows =
          await bookingsApi.listMine().timeout(const Duration(seconds: 10));
      List<MeetupRegistrationRow>? meetups;
      try {
        final raw = await meetupsApi
            .listMyRegistrations()
            .timeout(const Duration(seconds: 10));
        meetups = raw.map(MeetupRegistrationRow.fromJson).toList();
      } catch (_) {
        // Meetups are a secondary lane: keep what we had rather than fail.
        meetups = null;
      }
      if (!mounted || token != _loadToken) return;
      setState(() {
        _bookings = [
          for (final r in rows)
            _TableRow(BookingSummary.fromJson(r), BookingExtras.fromJson(r)),
        ];
        if (meetups != null) _meetups = meetups;
        if (_lane == _Lane.meetups && _meetups.isEmpty) _lane = _Lane.upcoming;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (err) {
      if (!mounted || token != _loadToken) return;
      // Keep any rows already on screen; the banner says what went wrong.
      setState(() {
        _error = bookingErrorText(err);
        _loading = false;
      });
    }
  }

  // ── Lanes ────────────────────────────────────────────────────────────────

  static bool _isUpcomingPhase(BookingPhase p) =>
      p == BookingPhase.pending ||
      p == BookingPhase.upcoming ||
      p == BookingPhase.live;

  List<_TableRow> get _upcoming {
    final rows = _bookings
        .where((r) => r.booking.table != null && _isUpcomingPhase(r.phase))
        .toList();
    int rank(_TableRow r) => r.phase == BookingPhase.pending ? 0 : 1;
    rows.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      final sa = a.startsAt, sb = b.startsAt;
      if (sa == null && sb == null) return 0;
      if (sa == null) return 1;
      if (sb == null) return -1;
      return sa.compareTo(sb);
    });
    return rows;
  }

  List<_TableRow> get _past {
    final rows = _bookings
        .where((r) =>
            r.booking.table != null &&
            !_isUpcomingPhase(r.phase) &&
            // An abandoned, unpaid hold was never a booking — keep Past clean.
            r.phase != BookingPhase.holdLapsed &&
            r.phase != BookingPhase.holdExpired)
        .toList();
    rows.sort((a, b) {
      final sa = a.startsAt, sb = b.startsAt;
      if (sa == null && sb == null) return 0;
      if (sa == null) return 1;
      if (sb == null) return -1;
      return sb.compareTo(sa);
    });
    return rows;
  }

  bool _meetupUpcoming(MeetupRegistrationRow r) {
    final status = r.registration.status;
    if (status == 'PENDING_PAYMENT') return true;
    if (status != 'CONFIRMED') return false;
    return DateTime.now()
        .isBefore(r.meetup.startsAt.toLocal().add(kBookingLiveWindow));
  }

  List<_Lane> get _lanes => [
        _Lane.upcoming,
        _Lane.past,
        if (_meetups.isNotEmpty) _Lane.meetups,
      ];

  // ── Navigation ───────────────────────────────────────────────────────────

  Future<void> _openBooking(_TableRow row) async {
    final b = row.booking;
    final table = b.table;
    if (table == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingDetailScreen(
          table: table,
          bookingId: b.id,
          checkInCode: b.checkInCode,
          status: b.status,
          seatsBooked: b.seatsBooked,
          amountPaid: b.amountPaid,
          cancelReason: b.cancelReason,
          extras: row.extras,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openMeetup(MeetupRegistrationRow m) async {
    final hasPass = m.registration.isConfirmed;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => hasPass
            ? MeetupPassScreen(meetup: m.meetup, registration: m.registration)
            : MeetupDetailScreen(meetupId: m.meetup.id),
      ),
    );
    if (mounted) _load();
  }

  void _findTable() {
    final cb = widget.onFindTable;
    if (cb != null) {
      cb();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final lanes = _lanes;
    final laneIndex = lanes.indexOf(_lane).clamp(0, lanes.length - 1);
    final bottom = widget.embedded
        ? kNytoNavClearance
        : NytoSpace.xxl + MediaQuery.paddingOf(context).bottom;

    final String stateKey;
    final Widget laneBody;
    if (!_loadedOnce && _loading) {
      stateKey = 'loading';
      laneBody = const _BookingsSkeleton();
    } else if (!_loadedOnce && _error != null) {
      stateKey = 'error';
      laneBody = Padding(
        padding: const EdgeInsets.only(top: NytoSpace.xxl),
        child: NytoEmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'Couldn’t load your bookings',
          message: _error!,
          actionLabel: 'Try again',
          onAction: _load,
        ),
      );
    } else {
      stateKey = 'lane';
      laneBody = _laneContent(reduced);
    }

    final list = RefreshIndicator(
      color: NytoColors.cta,
      backgroundColor: NytoColors.surfaceElevated,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          widget.embedded ? NytoSpace.md : NytoSpace.xs,
          NytoSpace.gutter,
          bottom,
        ),
        children: [
          Semantics(
            header: true,
            child: NytoScreenTitle(
              title: 'Your bookings',
              subtitle: 'Your tickets and entry codes, all in one place.',
              trailing: AnimatedOpacity(
                opacity: _loading && _loadedOnce ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NytoColors.cta,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          NytoSegmented(
            segments: [
              for (final l in lanes)
                NytoSegment(switch (l) {
                  _Lane.upcoming => 'Upcoming',
                  _Lane.past => 'Past',
                  _Lane.meetups => 'Meetups',
                }),
            ],
            index: laneIndex,
            onChanged: (i) => setState(() => _lane = lanes[i]),
          ),
          if (_error != null && _loadedOnce) ...[
            const SizedBox(height: NytoSpace.md),
            NytoErrorBanner(
              title: 'Couldn’t refresh',
              message: _error!,
              onRetry: _load,
              onDismiss: () => setState(() => _error = null),
            ),
          ],
          const SizedBox(height: NytoSpace.lg),
          AnimatedSwitcher(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey('$stateKey-${_lane.name}'),
              child: laneBody,
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) return list;

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: Stack(
        children: [
          const NytoAmbientField(),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    NytoSpace.gutter - 2,
                    NytoSpace.xs,
                    NytoSpace.gutter,
                    NytoSpace.xs,
                  ),
                  child: NytoBackButton(),
                ),
                Expanded(child: list),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reveal(bool reduced, int index, Widget child, Key key) {
    if (reduced) return KeyedSubtree(key: key, child: child);
    return NytoReveal(key: key, index: index, child: child);
  }

  Widget _laneContent(bool reduced) {
    switch (_lane) {
      case _Lane.upcoming:
        final rows = _upcoming;
        if (rows.isEmpty) {
          final upcomingMeetups = _meetups.where(_meetupUpcoming).length;
          return _EmptyLane(
            icon: Icons.confirmation_number_outlined,
            title: 'No nights booked yet',
            message: 'Pick a table on Home. Your ticket and entry code '
                'will live here.',
            actionLabel: 'Find a table',
            onAction: _findTable,
            secondaryLabel: upcomingMeetups > 0
                ? (upcomingMeetups == 1
                    ? 'See your meetup'
                    : 'See your $upcomingMeetups meetups')
                : null,
            onSecondary: () => setState(() => _lane = _Lane.meetups),
          );
        }
        final heroIndex = rows.indexWhere((r) =>
            r.phase == BookingPhase.upcoming || r.phase == BookingPhase.live);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i == heroIndex + 1 && heroIndex >= 0 && i < rows.length) ...[
                const SizedBox(height: NytoSpace.xs),
                Text('ALSO BOOKED', style: NytoText.eyebrow),
                const SizedBox(height: NytoSpace.sm),
              ],
              _reveal(
                reduced,
                i,
                _tableTicket(rows[i], dark: i == heroIndex),
                ValueKey('b-${rows[i].booking.id}'),
              ),
              const SizedBox(height: NytoSpace.md),
            ],
          ],
        );
      case _Lane.past:
        final rows = _past;
        if (rows.isEmpty) {
          return _EmptyLane(
            icon: Icons.history_rounded,
            title: 'Nothing here yet',
            message: 'Nights you’ve been to, and anything you cancel, '
                'show up here.',
            actionLabel: _bookings.isEmpty ? 'Find a table' : null,
            onAction: _findTable,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              _reveal(
                reduced,
                i,
                _tableTicket(rows[i]),
                ValueKey('p-${rows[i].booking.id}'),
              ),
              const SizedBox(height: NytoSpace.md),
            ],
          ],
        );
      case _Lane.meetups:
        final upcoming = _meetups.where(_meetupUpcoming).toList()
          ..sort((a, b) => a.meetup.startsAt.compareTo(b.meetup.startsAt));
        final earlier = _meetups.where((m) => !_meetupUpcoming(m)).toList()
          ..sort((a, b) => b.meetup.startsAt.compareTo(a.meetup.startsAt));
        if (upcoming.isEmpty && earlier.isEmpty) {
          return const _EmptyLane(
            icon: Icons.groups_outlined,
            title: 'No meetups yet',
            message: 'Meetups you join from Home show up here with your '
                'entry code.',
          );
        }
        var n = 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in upcoming) ...[
              _reveal(
                reduced,
                n++,
                _meetupTicket(m),
                ValueKey('m-${m.registration.id}'),
              ),
              const SizedBox(height: NytoSpace.md),
            ],
            if (earlier.isNotEmpty) ...[
              if (upcoming.isNotEmpty) ...[
                const SizedBox(height: NytoSpace.xs),
                Text('EARLIER', style: NytoText.eyebrow),
                const SizedBox(height: NytoSpace.sm),
              ],
              for (final m in earlier) ...[
                _reveal(
                  reduced,
                  n++,
                  _meetupTicket(m),
                  ValueKey('m-${m.registration.id}'),
                ),
                const SizedBox(height: NytoSpace.md),
              ],
            ],
          ],
        );
    }
  }

  // ── Ticket builders ──────────────────────────────────────────────────────

  Widget _tableTicket(_TableRow row, {bool dark = false}) {
    final b = row.booking;
    final t = b.table!;
    final phase = row.phase;
    final tag = bookingTagFor(phase);
    final venue = (b.venueName?.trim().isNotEmpty ?? false)
        ? b.venueName!.trim()
        : (b.area ?? 'NYTO table');
    final area = (b.area ?? '').trim();
    final line = [
      NytoFormat.time(t.timeLabel),
      if (area.isNotEmpty && !venue.toLowerCase().contains(area.toLowerCase()))
        area,
    ].join(' · ');
    final code = b.checkInCode;
    final hasCode = code != null && code.isNotEmpty && b.isConfirmed;
    final muted = !_isUpcomingPhase(phase);

    final _Stub stub = switch (phase) {
      BookingPhase.pending => _Stub(
          icon: Icons.hourglass_bottom_rounded,
          label: 'Seat held',
          countdownTo: row.extras.holdEndsAt,
          action: 'Finish payment',
        ),
      BookingPhase.upcoming || BookingPhase.live => hasCode
          ? _Stub(
              icon: Icons.confirmation_number_outlined,
              label: 'Entry code',
              code: code,
            )
          : const _Stub(
              icon: Icons.confirmation_number_outlined,
              label: 'Entry code on its way',
            ),
      BookingPhase.attended => _Stub(
          icon: Icons.how_to_reg_rounded,
          label: b.checkedInAt == null
              ? 'Checked in at the door'
              : 'Checked in at ${bookingClock(b.checkedInAt!)}',
        ),
      BookingPhase.past => const _Stub(
          icon: Icons.history_rounded,
          label: 'Night finished',
        ),
      BookingPhase.noShow => const _Stub(
          icon: Icons.person_off_outlined,
          label: 'No entry recorded at the door',
        ),
      _ => _Stub(
          icon: Icons.receipt_long_outlined,
          label: bookingRefundLine(b, row.extras) ?? 'Nothing was charged',
        ),
    };

    final dateWords = t.startsAt != null
        ? NytoFormat.dayDate(t.startsAt!.toLocal())
        : '${t.weekday}, ${t.dateLabel}';

    return _BookingTicketCard(
      dark: dark,
      eyebrow: dark
          ? 'NEXT UP · ${t.mealLabel.toUpperCase()}'
          : t.mealLabel.toUpperCase(),
      weekday: t.weekday.toUpperCase(),
      day: bookingDayOf(t),
      month: bookingMonthOf(t),
      mutedDate: muted,
      title: venue,
      line: line,
      tag: tag,
      stub: stub,
      onCountdownDone: _load,
      semanticsLabel: [
        '${tag.label}.',
        '$venue, $dateWords, ${NytoFormat.time(t.timeLabel)}.',
        if (hasCode && _isUpcomingPhase(phase))
          'Entry code ${code.split('').join(' ')}.',
        if (phase == BookingPhase.pending) 'Finish payment to keep the seat.',
      ].join(' '),
      onTap: () => _openBooking(row),
    );
  }

  Widget _meetupTicket(MeetupRegistrationRow m) {
    final reg = m.registration;
    final meetup = m.meetup;
    final start = meetup.startsAt.toLocal();
    final now = DateTime.now();
    final BookingTag tag;
    final _Stub stub;
    final code = reg.checkInCode;
    final hasCode = code != null && code.isNotEmpty;
    var muted = true;

    switch (reg.status) {
      case 'PENDING_PAYMENT':
        muted = false;
        tag = bookingTagFor(BookingPhase.pending);
        stub = const _Stub(
          icon: Icons.hourglass_bottom_rounded,
          label: 'Spot held while you pay',
          action: 'Finish payment',
        );
      case 'CONFIRMED':
        if (now.isBefore(start)) {
          muted = false;
          tag = (
            label: 'Going',
            tone: NytoTagTone.accent,
            icon: Icons.check_circle_rounded,
          );
        } else if (now.isBefore(start.add(kBookingLiveWindow))) {
          muted = false;
          tag = bookingTagFor(BookingPhase.live);
        } else {
          tag = bookingTagFor(BookingPhase.past);
        }
        stub = hasCode && !muted
            ? _Stub(
                icon: Icons.confirmation_number_outlined,
                label: 'Entry code',
                code: code,
              )
            : _Stub(
                icon: muted
                    ? Icons.history_rounded
                    : Icons.confirmation_number_outlined,
                label: muted ? 'Meetup finished' : 'Open your pass',
              );
      case 'ATTENDED':
        tag = bookingTagFor(BookingPhase.attended);
        stub = const _Stub(
          icon: Icons.how_to_reg_rounded,
          label: 'Checked in at the door',
        );
      case 'NO_SHOW':
        tag = bookingTagFor(BookingPhase.noShow);
        stub = const _Stub(
          icon: Icons.person_off_outlined,
          label: 'No entry recorded at the door',
        );
      default:
        tag = (
          label: 'Cancelled',
          tone: NytoTagTone.danger,
          icon: Icons.close_rounded,
        );
        final paid = reg.amountPaid ?? 0;
        stub = _Stub(
          icon: Icons.receipt_long_outlined,
          label: paid > 0
              ? '${NytoFormat.inr(paid)} paid · contact NYTO about a refund'
              : 'Nothing was charged',
        );
    }

    final group = meetup.groupName?.trim() ?? '';
    return _BookingTicketCard(
      eyebrow: 'MEETUP',
      weekday: NytoFormat.weekdayShort(start).toUpperCase(),
      day: '${start.day}',
      month: NytoFormat.monthShort(start).toUpperCase(),
      mutedDate: muted,
      title: meetup.title,
      line: [bookingClock(start), meetup.publicLocation]
          .where((s) => s.trim().isNotEmpty)
          .join(' · '),
      tag: tag,
      stub: stub,
      semanticsLabel: [
        '${tag.label}.',
        '${meetup.title}, ${NytoFormat.dayDate(start)}, ${bookingClock(start)}.',
        if (hasCode && !muted) 'Entry code ${code.split('').join(' ')}.',
      ].join(' '),
      onTap: () => _openMeetup(m),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Ticket card
// ═══════════════════════════════════════════════════════════════════════════

/// What the tear-off stub says.
class _Stub {
  const _Stub({
    required this.icon,
    required this.label,
    this.code,
    this.action,
    this.countdownTo,
  });

  final IconData icon;
  final String label;

  /// Mono entry code on the right.
  final String? code;

  /// Green call to action on the right ("Finish payment").
  final String? action;

  /// Live mm:ss after the label (payment holds).
  final DateTime? countdownTo;
}

/// Ticket-style booking card: date block · details · perforated stub with
/// real notches. [dark] is the "next up" hero on the ticket gradient.
class _BookingTicketCard extends StatelessWidget {
  const _BookingTicketCard({
    required this.eyebrow,
    required this.weekday,
    required this.day,
    required this.month,
    required this.title,
    required this.line,
    required this.tag,
    required this.stub,
    required this.semanticsLabel,
    required this.onTap,
    this.mutedDate = false,
    this.dark = false,
    this.onCountdownDone,
  });

  final String eyebrow;
  final String weekday;
  final String day;
  final String month;
  final String title;
  final String line;
  final BookingTag tag;
  final _Stub stub;
  final String semanticsLabel;
  final VoidCallback onTap;
  final bool mutedDate;
  final bool dark;
  final VoidCallback? onCountdownDone;

  @override
  Widget build(BuildContext context) {
    final r = MediaQuery.textScalerOf(context).scale(100) / 100;
    final stubHeight = (dark ? 40 : 32) + 24 * r;
    final shape = BookingTicketBorder(
      tearFromBottom: stubHeight,
      radius: dark ? NytoRadius.hero : NytoRadius.card,
      notch: dark ? 12 : 10,
      side: dark ? BorderSide.none : const BorderSide(color: NytoColors.border),
    );
    final fg = dark ? Colors.white : NytoColors.headline;
    final soft = dark
        ? Colors.white.withValues(alpha: 0.72)
        : NytoColors.subtext;

    final tagWidget = NytoTag(
      tag.label,
      tone: dark ? NytoTagTone.onDark : tag.tone,
      icon: tag.icon,
      dense: true,
    );

    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.98,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: dark ? null : NytoColors.surfaceElevated,
            gradient: dark ? NytoGradients.ticket : null,
            shape: shape,
            shadows: dark ? NytoShadow.hero : NytoShadow.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, dark ? 18 : 16, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookingDateBlock(
                      weekday: weekday,
                      day: day,
                      month: month,
                      muted: mutedDate,
                      onDark: dark,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  eyebrow,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: NytoText.eyebrow.copyWith(
                                    fontSize: 10.5,
                                    color: dark
                                        ? Colors.white.withValues(alpha: 0.72)
                                        : NytoColors.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: NytoSpace.xs),
                              Flexible(child: tagWidget),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: (dark ? NytoText.title2 : NytoText.title3)
                                .copyWith(color: fg),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.footnote.copyWith(color: soft),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: stubHeight,
                child: Column(
                  children: [
                    BookingPerforation(onDark: dark, inset: 16),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                        child: _stubRow(fg, soft),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stubRow(Color fg, Color soft) {
    final label = Text(
      stub.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: NytoText.footnote.copyWith(color: stub.code != null ? soft : fg),
    );
    final Widget trailing;
    if (stub.code != null) {
      trailing = Text(
        stub.code!,
        style: NytoText.code.copyWith(
          fontSize: dark ? 20 : 17,
          fontWeight: FontWeight.w700,
          letterSpacing: dark ? 4 : 3,
          color: fg,
        ),
      );
    } else if (stub.action != null) {
      trailing = Text(
        stub.action!,
        style: NytoText.label.copyWith(
          color: dark ? Colors.white : NytoColors.cta,
        ),
      );
    } else {
      trailing = const SizedBox.shrink();
    }

    return Row(
      children: [
        Icon(stub.icon, size: 18, color: soft),
        const SizedBox(width: 8),
        if (stub.countdownTo != null)
          Expanded(
            child: BookingCountdown(
              target: stub.countdownTo!,
              onDone: onCountdownDone,
              builder: (left) => Row(
                children: [
                  Flexible(child: label),
                  const SizedBox(width: 6),
                  Text(
                    bookingClockCountdown(left),
                    style: NytoText.mono.copyWith(
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(child: label),
        const SizedBox(width: NytoSpace.xs),
        trailing,
        Icon(Icons.chevron_right_rounded, size: 20, color: soft),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// States
// ═══════════════════════════════════════════════════════════════════════════

class _EmptyLane extends StatelessWidget {
  const _EmptyLane({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: NytoSpace.xxl),
      child: NytoEmptyState(
        icon: icon,
        title: title,
        message: message,
        actionLabel: actionLabel,
        onAction: onAction,
        secondaryLabel: secondaryLabel,
        onSecondary: onSecondary,
      ),
    );
  }
}

/// Mirrors the ticket layout: date block, two lines, tear line, stub.
class _BookingsSkeleton extends StatelessWidget {
  const _BookingsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading your bookings',
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const _TicketSkeleton(),
            const SizedBox(height: NytoSpace.md),
          ],
        ],
      ),
    );
  }
}

class _TicketSkeleton extends StatelessWidget {
  const _TicketSkeleton();

  @override
  Widget build(BuildContext context) {
    const stubHeight = 56.0;
    return const DecoratedBox(
      decoration: ShapeDecoration(
        color: NytoColors.surfaceElevated,
        shape: BookingTicketBorder(
          tearFromBottom: stubHeight,
          side: BorderSide(color: NytoColors.border),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NytoSkeleton(width: 60, height: 78, radius: NytoRadius.input),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          NytoSkeleton(width: 96, height: 10),
                          Spacer(),
                          NytoSkeleton(width: 78, height: 20, radius: 10),
                        ],
                      ),
                      SizedBox(height: 12),
                      NytoSkeleton(width: 170, height: 20),
                      SizedBox(height: 10),
                      NytoSkeleton(width: 120, height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: stubHeight,
            child: Column(
              children: [
                BookingPerforation(inset: 16),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        NytoSkeleton(width: 90, height: 12),
                        Spacer(),
                        NytoSkeleton(width: 84, height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
