import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart' show NytoAmbientField;
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/booking.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/payment_screen.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/table/table_chat_screen.dart';
import 'package:nyto_app/features/table/table_menu_gallery.dart';
import 'package:nyto_app/features/table/table_reveal_screen.dart';

/// Booking detail: the night, the VENUE ENTRY ticket, the tablemate reveal,
/// and cancel / finish-payment actions.
class BookingDetailScreen extends StatefulWidget {
  const BookingDetailScreen({
    super.key,
    required this.table,
    required this.bookingId,
    this.checkInCode,
    this.status,
    this.exitToBookings = false,
    this.seatsBooked,
    this.amountPaid,
    this.cancelReason,
    this.extras,
  });

  final UpcomingTable table;
  final String bookingId;
  final String? checkInCode;
  final String? status;

  /// After payment, the stack has no Bookings tab under this screen.
  /// Back should reset to Home on the Bookings tab instead of popping.
  final bool exitToBookings;

  /// Optional values the list already knows, so the first frame is complete
  /// before `/bookings/:id` answers.
  final int? seatsBooked;
  final int? amountPaid;
  final String? cancelReason;
  final BookingExtras? extras;

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  late UpcomingTable _table;
  String? _checkInCode;
  late String _status;
  String? _cancelReason;
  late int _seatsBooked;
  int? _amountPaid;
  DateTime? _checkedInAt;
  BookingExtras _extras = const BookingExtras();
  BookingPricing? _pricing;

  bool _refreshing = false;
  String? _refreshError;
  bool _cancelling = false;
  String? _cancelError;

  Map<String, dynamic>? _reveal;
  bool _revealLoading = false;
  String? _revealError;

  static const _dayMap = {
    'Mon': 'Monday',
    'Tue': 'Tuesday',
    'Wed': 'Wednesday',
    'Thu': 'Thursday',
    'Fri': 'Friday',
    'Sat': 'Saturday',
    'Sun': 'Sunday',
  };

  bool get _isDemo => widget.bookingId.startsWith('demo-');

  @override
  void initState() {
    super.initState();
    _table = widget.table;
    _checkInCode = widget.checkInCode;
    _status = widget.status ?? 'CONFIRMED';
    _cancelReason = widget.cancelReason;
    _seatsBooked = widget.seatsBooked ?? 1;
    _amountPaid = widget.amountPaid;
    _extras = widget.extras ?? const BookingExtras();
    _refresh();
    if (_revealEligibleStatus) _loadReveal();
  }

  // ── Derived ──────────────────────────────────────────────────────────────

  BookingSummary get _summary => BookingSummary(
        id: widget.bookingId,
        status: _status,
        seatsBooked: _seatsBooked,
        bookingType: 'SOLO',
        checkInCode: _checkInCode,
        amountPaid: _amountPaid,
        checkedInAt: _checkedInAt,
        cancelReason: _cancelReason,
        table: _table,
      );

  BookingPhase get _phase => bookingPhaseOf(_summary, _extras);

  bool get _isPaidSeat => _status == 'CONFIRMED' || _status == 'ATTENDED';

  /// The server serves reveal to every paid seat, including no-shows.
  bool get _revealEligibleStatus => _isPaidSeat || _status == 'NO_SHOW';

  bool get _canCancel => _summary.canCancel && !_isDemo;

  String get _dayLong => _dayMap[_table.weekday] ?? _table.weekday;

  String get _venueTitle {
    final v = _table.venueName?.trim() ?? '';
    return v.isNotEmpty ? v : _table.area;
  }

  String get _placeLine {
    final v = _table.venueName?.trim() ?? '';
    final parts = <String>[
      if (v.isNotEmpty && !v.toLowerCase().contains(_table.area.toLowerCase()))
        _table.area,
      _table.city,
    ].where((s) => s.trim().isNotEmpty).toList();
    return parts.join(' · ');
  }

  int? get _paidAmount => _extras.paymentAmount ?? _amountPaid;

  BookingPricing get _duePricing =>
      _pricing ?? BookingPricing.forSeats(_table.priceInr, _seatsBooked);

  // ── Data ─────────────────────────────────────────────────────────────────

  Future<void> _refresh() async {
    if (_isDemo) return;
    setState(() {
      _refreshing = true;
      _refreshError = null;
    });
    try {
      final res = await bookingsApi
          .get(widget.bookingId)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final bookingMap = res['booking'];
      final summary = bookingMap is Map<String, dynamic>
          ? BookingSummary.fromJson({
              ...bookingMap,
              'checkInCode': res['checkInCode'] ?? bookingMap['checkInCode'],
            })
          : null;
      final wasRevealEligible = _revealEligibleStatus;
      setState(() {
        if (summary?.table != null) _table = summary!.table!;
        _checkInCode = summary?.checkInCode ??
            res['checkInCode'] as String? ??
            _checkInCode;
        _status = summary?.status ?? _status;
        _cancelReason = summary?.cancelReason ?? _cancelReason;
        _seatsBooked = summary?.seatsBooked ?? _seatsBooked;
        _amountPaid = summary?.amountPaid ?? _amountPaid;
        _checkedInAt = summary?.checkedInAt ?? _checkedInAt;
        if (bookingMap is Map<String, dynamic>) {
          _extras = BookingExtras.fromJson(bookingMap);
        }
        final pricing = res['pricing'];
        if (pricing is Map<String, dynamic>) {
          _pricing = BookingPricing.fromJson(pricing);
        }
        if (_status == 'CANCELLED') _checkInCode = null;
        _refreshing = false;
      });
      if (!wasRevealEligible && _revealEligibleStatus && _reveal == null) {
        _loadReveal();
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _refreshing = false;
        _refreshError = bookingErrorText(err);
      });
    }
  }

  Future<void> _loadReveal() async {
    if (_isDemo || _revealLoading) return;
    setState(() {
      _revealLoading = true;
      _revealError = null;
    });
    try {
      final res = await bookingsApi
          .reveal(widget.bookingId)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final reveal = res['reveal'];
      setState(() {
        _reveal = reveal is Map<String, dynamic> ? reveal : null;
        _revealLoading = false;
        if (_reveal == null) _revealError = 'The reveal came back empty.';
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _revealLoading = false;
        _revealError = bookingErrorText(err);
      });
    }
  }

  Future<void> _pullToRefresh() async {
    await _refresh();
    if (_revealEligibleStatus) await _loadReveal();
  }

  // ── Navigation & actions ─────────────────────────────────────────────────

  void _leave() {
    if (!widget.exitToBookings && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => const HomeScreen(initialTab: 2),
      ),
      (_) => false,
    );
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableChatScreen(
          tableId: _table.id,
          venueName: _venueTitle,
          dayLabel: _dayLong,
          timeLabel: _table.timeLabel,
        ),
      ),
    );
  }

  void _openReveal() {
    if (_isDemo) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableRevealScreen(
          bookingId: widget.bookingId,
          tableId: _table.id,
          venueName: _venueTitle,
        ),
      ),
    );
  }

  Future<void> _finishPayment() async {
    if (_isDemo) return;
    final p = _duePricing;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentScreen(
          table: _table,
          seatCount: _seatsBooked,
          bookingId: widget.bookingId,
          seatSubtotal: p.seatSubtotal,
          gst: p.gst,
          total: p.total,
          holdExpiresAt: _extras.holdEndsAt,
          autoStart: true,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _copyCode() async {
    final code = _checkInCode;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    showNytoToast(context, 'Entry code copied');
  }

  Future<void> _cancelBooking() async {
    if (!_canCancel || _cancelling) return;
    final wasPaid = _isPaidSeat;
    final amount = _paidAmount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _CancelDialog(
        paid: wasPaid,
        amount: amount,
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _cancelling = true;
      _cancelError = null;
    });
    try {
      await bookingsApi
          .cancel(widget.bookingId)
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      setState(() => _cancelling = false);
      showNytoToast(
        context,
        wasPaid ? 'Booking cancelled. Refund started.' : 'Hold released',
      );
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _cancelling = false;
        _cancelError = bookingErrorText(err);
      });
      // The server cancels before it refunds, so the booking may already be
      // cancelled even when the refund call failed. Show the real state.
      await _refresh();
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final phase = _phase;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final sections = <Widget>[
      _header(phase),
      const SizedBox(height: NytoSpace.xl),
      if (_isPaidSeat)
        _EntryTicket(
          table: _table,
          venueTitle: _venueTitle,
          placeLine: _placeLine,
          code: _checkInCode,
          seats: _seatsBooked,
          attended: _status == 'ATTENDED',
          live: phase == BookingPhase.live,
          onCopy: _copyCode,
          onRefresh: _refresh,
        )
      else
        _StatusTicket(
          table: _table,
          venueTitle: _venueTitle,
          placeLine: _placeLine,
          phase: phase,
          holdEndsAt: _extras.holdEndsAt,
          refundLine: bookingRefundLine(_summary, _extras),
          onHoldElapsed: _refresh,
        ),
      if (_cancelError != null) ...[
        const SizedBox(height: NytoSpace.md),
        NytoErrorBanner(
          title: _status == 'CANCELLED'
              ? 'Cancelled, but the refund didn’t go through'
              : 'Couldn’t cancel',
          message: _status == 'CANCELLED'
              ? '$_cancelError\n\nYour seat is released. Contact NYTO support '
                  'from Profile and we’ll sort the refund.'
              : _cancelError!,
          onDismiss: () => setState(() => _cancelError = null),
        ),
      ],
      if (_refreshError != null) ...[
        const SizedBox(height: NytoSpace.md),
        NytoErrorBanner(
          title: 'Couldn’t refresh this booking',
          message: _refreshError!,
          onRetry: _refresh,
        ),
      ],
      if (phase == BookingPhase.pending) ...[
        const SizedBox(height: NytoSpace.lg),
        NytoButton(
          label: 'Pay ${NytoFormat.inr(_duePricing.total)} to confirm',
          icon: Icons.lock_rounded,
          onPressed: _isDemo ? null : _finishPayment,
        ),
        const SizedBox(height: NytoSpace.xs),
        Text(
          '${NytoFormat.inr(_duePricing.seatSubtotal)} + '
          '${NytoFormat.inr(_duePricing.gst)} GST. UPI or card via Razorpay.',
          textAlign: TextAlign.center,
          style: NytoText.caption,
        ),
      ],
      if (_isPaidSeat || _status == 'NO_SHOW') ...[
        const SizedBox(height: NytoSpace.section),
        _RevealSection(
          loading: _revealLoading && _reveal == null,
          error: _revealError,
          reveal: _reveal,
          past: phase == BookingPhase.past ||
              phase == BookingPhase.attended ||
              phase == BookingPhase.noShow,
          fallbackOpensAt: _table.startsAt?.subtract(const Duration(hours: 24)),
          onRetry: _loadReveal,
          onOpenReveal: _isDemo ? null : _openReveal,
          onOpenChat: _isPaidSeat ? _openChat : null,
        ),
      ],
      const SizedBox(height: NytoSpace.section),
      NytoSectionHeader(
        title: 'The night',
        subtitle: _status == 'CANCELLED' ? 'What you had booked.' : null,
      ),
      const SizedBox(height: NytoSpace.sm),
      _NightCard(
        whenLine: '$_dayLong, ${_table.dateLabel} · '
            '${NytoFormat.time(_table.timeLabel)}',
        whenSub: _table.mealLabel,
        whereLine: _venueTitle,
        whereSub: _placeLine,
        tableLine: '${_table.tableTypeLabel} · table of ${_table.capacity}',
        tableSub: _table.paymentTypeLabel,
        seatsLine: _seatsBooked == 1 ? '1 seat' : '$_seatsBooked seats',
        moneyLine: _moneyLine(),
      ),
      if (_status != 'CANCELLED') ...[
        const SizedBox(height: NytoSpace.section),
        const NytoSectionHeader(title: 'On the table'),
        const SizedBox(height: NytoSpace.sm),
        TableMenuGallery(tableId: _table.id, inclusions: _table.inclusions),
      ],
      if (_canCancel) ...[
        const SizedBox(height: NytoSpace.section),
        _CancelBlock(
          paid: _isPaidSeat,
          amount: _paidAmount,
          loading: _cancelling,
          onCancel: _cancelBooking,
        ),
      ],
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: Stack(
          children: [
            const NytoAmbientField(),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NytoSpace.gutter - 2,
                      NytoSpace.xs,
                      NytoSpace.gutter - 2,
                      0,
                    ),
                    child: Row(
                      children: [
                        NytoBackButton(onPressed: _leave),
                        const Spacer(),
                        AnimatedOpacity(
                          opacity: _refreshing ? 1 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: NytoColors.cta,
                              semanticsLabel: 'Refreshing booking',
                            ),
                          ),
                        ),
                        const SizedBox(width: NytoSpace.sm),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: NytoColors.cta,
                      backgroundColor: NytoColors.surfaceElevated,
                      onRefresh: _pullToRefresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          NytoSpace.gutter,
                          NytoSpace.md,
                          NytoSpace.gutter,
                          NytoSpace.xxl + MediaQuery.paddingOf(context).bottom,
                        ),
                        children: _staggered(sections, reduced),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Wraps content sections in a staggered entrance. Keys are stable per
  /// section type, so a banner appearing later never replays the others.
  List<Widget> _staggered(List<Widget> sections, bool reduced) {
    final seen = <String, int>{};
    var order = 0;
    final out = <Widget>[];
    for (final s in sections) {
      if (s is SizedBox || reduced) {
        out.add(s);
        continue;
      }
      final type = s.runtimeType.toString();
      final n = seen[type] = (seen[type] ?? 0) + 1;
      out.add(
        NytoReveal(key: ValueKey('$type#$n'), index: order++, child: s),
      );
    }
    return out;
  }

  String? _moneyLine() {
    final amount = _paidAmount;
    switch (_status) {
      case 'PENDING_PAYMENT':
        return '${NytoFormat.inr(_duePricing.total)} due · incl. GST';
      case 'CANCELLED':
        return bookingRefundLine(_summary, _extras);
      default:
        if (amount == null || amount <= 0) return null;
        final paidAt = _extras.paidAt;
        return paidAt == null
            ? '${NytoFormat.inr(amount)} paid'
            : '${NytoFormat.inr(amount)} paid · ${NytoFormat.dayDate(paidAt)}';
    }
  }

  Widget _header(BookingPhase phase) {
    final (String eyebrow, String title, String subtitle) = switch (phase) {
      BookingPhase.pending => (
          'Payment pending',
          'Finish paying to keep your seat.',
          'Your seat is held for 20 minutes from booking. '
              'After that it goes back to the table.',
        ),
      BookingPhase.holdLapsed || BookingPhase.holdExpired => (
          'Hold expired',
          'This hold has lapsed.',
          'Payment wasn’t completed, so nothing was charged and the seat '
              'went back to the table.',
        ),
      BookingPhase.upcoming => (
          'Seat confirmed',
          'Your seat is set.',
          'Show the entry code below at the door.',
        ),
      BookingPhase.live => (
          'Happening now',
          'Your table is starting.',
          'Head in and show the entry code at the door.',
        ),
      BookingPhase.past => (
          'Past night',
          'This night has passed.',
          'Thanks for coming out with NYTO.',
        ),
      BookingPhase.attended => (
          'Checked in',
          'You were there.',
          _checkedInAt == null
              ? 'Hope the table was a good one.'
              : 'Checked in at ${bookingClock(_checkedInAt!)}. '
                  'Hope the table was a good one.',
        ),
      BookingPhase.cancelledByYou => (
          'Cancelled',
          'You cancelled this booking.',
          'Your seat went back to the table.',
        ),
      BookingPhase.cancelledByNyto => (
          'Cancelled',
          'NYTO cancelled this night.',
          'Sorry about that. Anything you paid comes back to your original '
              'payment method.',
        ),
      BookingPhase.noShow => (
          'No-show',
          'You were marked as a no-show.',
          'If that’s wrong, contact NYTO support from Profile and we’ll '
              'take a look.',
        ),
    };
    return Semantics(
      header: true,
      child: NytoScreenTitle(
        eyebrow: eyebrow,
        title: title,
        subtitle: subtitle,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Dark VENUE ENTRY ticket — paid seats
// ═══════════════════════════════════════════════════════════════════════════

class _EntryTicket extends StatelessWidget {
  const _EntryTicket({
    required this.table,
    required this.venueTitle,
    required this.placeLine,
    required this.code,
    required this.seats,
    required this.attended,
    required this.live,
    required this.onCopy,
    required this.onRefresh,
  });

  final UpcomingTable table;
  final String venueTitle;
  final String placeLine;
  final String? code;
  final int seats;
  final bool attended;
  final bool live;
  final VoidCallback onCopy;
  final VoidCallback onRefresh;

  static final _white72 = Colors.white.withValues(alpha: 0.72);
  static final _white60 = Colors.white.withValues(alpha: 0.6);

  @override
  Widget build(BuildContext context) {
    final r = MediaQuery.textScalerOf(context).scale(100) / 100;
    final hasCode = code != null && code!.isNotEmpty;
    // Stub height is fixed so the notches land exactly on the tear line.
    final stubHeight = hasCode ? 130 + 72 * r : 96 + 40 * r;
    final shape = BookingTicketBorder(
      tearFromBottom: stubHeight,
      radius: NytoRadius.hero,
      notch: 12,
    );

    return Semantics(
      container: true,
      label: hasCode
          ? 'Venue entry ticket. $venueTitle, ${table.weekday} '
              '${table.dateLabel}, ${NytoFormat.time(table.timeLabel)}. '
              'Entry code ${code!.split('').join(' ')}.'
          : 'Venue entry ticket. $venueTitle. Entry code not issued yet.',
      child: DecoratedBox(
        decoration: ShapeDecoration(
          gradient: NytoGradients.ticket,
          shape: shape,
          shadows: NytoShadow.hero,
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Stack(
            children: [
              // One soft light across the top right — depth, not decor.
              Positioned(
                top: -90,
                right: -70,
                child: IgnorePointer(
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          NytoColors.ctaSoft.withValues(alpha: 0.32),
                          NytoColors.ctaSoft.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.confirmation_number_outlined,
                              size: 16,
                              color: _white72,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'VENUE ENTRY',
                              style: NytoText.eyebrow.copyWith(color: _white72),
                            ),
                            const Spacer(),
                            if (attended)
                              const NytoTag(
                                'Checked in',
                                tone: NytoTagTone.onDark,
                                icon: Icons.how_to_reg_rounded,
                                dense: true,
                              )
                            else if (live)
                              const NytoTag(
                                'Happening now',
                                tone: NytoTagTone.onDark,
                                icon: Icons.radio_button_checked_rounded,
                                dense: true,
                              )
                            else
                              Text(
                                'NYTO',
                                style: NytoText.title3.copyWith(
                                  fontSize: 15,
                                  letterSpacing: 3.2,
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        Text(
                          '${table.weekday}, ${table.dateLabel}',
                          style: NytoText.title1.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          venueTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: NytoText.bodyStrong.copyWith(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                        if (placeLine.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            placeLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.footnote.copyWith(color: _white72),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _TicketFact(
                                label: 'Time',
                                value: NytoFormat.time(table.timeLabel),
                              ),
                            ),
                            Expanded(
                              child: _TicketFact(
                                label: 'Table',
                                value: table.tableTypeLabel,
                              ),
                            ),
                            Expanded(
                              child: _TicketFact(
                                label: 'Guests',
                                value: seats == 1 ? '1 seat' : '$seats seats',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: stubHeight,
                    child: Column(
                      children: [
                        const BookingPerforation(onDark: true, inset: 22),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                            child: hasCode
                                ? _codeStub(context)
                                : _pendingCodeStub(),
                          ),
                        ),
                      ],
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

  Widget _codeStub(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'ENTRY CODE',
          style: NytoText.eyebrow.copyWith(color: _white60),
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            code!,
            style: NytoText.code.copyWith(
              fontSize: 36,
              fontWeight: FontWeight.w700,
              letterSpacing: 8,
              color: attended ? _white72 : Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          attended
              ? 'Already used at the door.'
              : 'Show this at the door. Staff enter it to check you in.',
          textAlign: TextAlign.center,
          maxLines: 2,
          style: NytoText.caption.copyWith(color: _white60),
        ),
        const Spacer(),
        NytoButton(
          label: 'Copy code',
          icon: Icons.copy_rounded,
          variant: NytoButtonVariant.onDark,
          size: NytoButtonSize.medium,
          onPressed: onCopy,
        ),
      ],
    );
  }

  Widget _pendingCodeStub() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Your entry code appears here once payment settles.',
          textAlign: TextAlign.center,
          maxLines: 2,
          style: NytoText.footnote.copyWith(color: _white72),
        ),
        const SizedBox(height: 10),
        NytoButton(
          label: 'Check again',
          icon: Icons.refresh_rounded,
          variant: NytoButtonVariant.onDark,
          size: NytoButtonSize.small,
          expand: false,
          onPressed: onRefresh,
        ),
      ],
    );
  }
}

class _TicketFact extends StatelessWidget {
  const _TicketFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: NytoText.eyebrow.copyWith(
            fontSize: 10,
            color: _EntryTicket._white60,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: NytoText.label.copyWith(fontSize: 14, color: Colors.white),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Light ticket — pending, cancelled, no-show
// ═══════════════════════════════════════════════════════════════════════════

class _StatusTicket extends StatelessWidget {
  const _StatusTicket({
    required this.table,
    required this.venueTitle,
    required this.placeLine,
    required this.phase,
    required this.holdEndsAt,
    required this.refundLine,
    required this.onHoldElapsed,
  });

  final UpcomingTable table;
  final String venueTitle;
  final String placeLine;
  final BookingPhase phase;
  final DateTime? holdEndsAt;
  final String? refundLine;
  final VoidCallback onHoldElapsed;

  @override
  Widget build(BuildContext context) {
    final r = MediaQuery.textScalerOf(context).scale(100) / 100;
    final stubHeight = 34 + 24 * r;
    final shape = BookingTicketBorder(
      tearFromBottom: stubHeight,
      side: const BorderSide(color: NytoColors.border),
    );
    final tag = bookingTagFor(phase);
    final muted = phase != BookingPhase.pending;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: NytoColors.surfaceElevated,
        shape: shape,
        shadows: NytoShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookingDateBlock(
                  weekday: table.weekday.toUpperCase(),
                  day: bookingDayOf(table),
                  month: bookingMonthOf(table),
                  muted: muted,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NytoTag(
                        tag.label,
                        tone: tag.tone,
                        icon: tag.icon,
                        dense: true,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        venueTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: NytoText.title3,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          '${table.mealLabel} · ${NytoFormat.time(table.timeLabel)}',
                          if (placeLine.isNotEmpty) placeLine,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: NytoText.footnote,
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
                const BookingPerforation(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        Icon(
                          phase == BookingPhase.pending
                              ? Icons.hourglass_bottom_rounded
                              : Icons.receipt_long_rounded,
                          size: 18,
                          color: NytoColors.subtext,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: _stubText()),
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

  Widget _stubText() {
    if (phase == BookingPhase.pending && holdEndsAt != null) {
      return BookingCountdown(
        target: holdEndsAt!,
        onDone: onHoldElapsed,
        builder: (left) => Row(
          children: [
            Expanded(
              child: Text(
                'Seat held for',
                style: NytoText.footnote,
              ),
            ),
            Text(
              bookingClockCountdown(left),
              style: NytoText.mono.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: NytoColors.headline,
              ),
            ),
          ],
        ),
      );
    }
    final text = switch (phase) {
      BookingPhase.pending => 'Seat held while you pay',
      BookingPhase.noShow => 'No entry recorded at the door',
      _ => refundLine ?? 'Nothing was charged',
    };
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: NytoText.footnote.copyWith(color: NytoColors.headline),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tablemates reveal
// ═══════════════════════════════════════════════════════════════════════════

class _RevealSection extends StatelessWidget {
  const _RevealSection({
    required this.loading,
    required this.error,
    required this.reveal,
    required this.past,
    required this.fallbackOpensAt,
    required this.onRetry,
    required this.onOpenReveal,
    required this.onOpenChat,
  });

  final bool loading;
  final String? error;
  final Map<String, dynamic>? reveal;
  final bool past;
  final DateTime? fallbackOpensAt;
  final VoidCallback onRetry;
  final VoidCallback? onOpenReveal;
  final VoidCallback? onOpenChat;

  bool get _revealed => reveal?['revealed'] == true;

  DateTime? get _opensAt {
    final raw = reveal?['revealOpensAt'];
    final parsed = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    return parsed ?? fallbackOpensAt?.toLocal();
  }

  List<String> get _mates {
    final raw = reveal?['mates'];
    if (raw is! List) return const [];
    return raw
        .map((e) => e is Map && e['label'] is String ? e['label'] as String : null)
        .whereType<String>()
        .map((label) => label.split(' · ').first.trim())
        .where((name) => name.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (loading) {
      body = const NytoCard(
        child: Row(
          children: [
            NytoSkeleton(width: 40, height: 40, radius: 20),
            SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NytoSkeleton(width: 160, height: 14),
                  SizedBox(height: 8),
                  NytoSkeleton(width: 220, height: 12),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (error != null && reveal == null) {
      body = NytoErrorBanner(
        title: 'Couldn’t load your tablemates',
        message: error!,
        onRetry: onRetry,
      );
    } else if (_revealed) {
      body = _unlocked();
    } else {
      body = _locked();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NytoSectionHeader(
          title: past ? 'Who was at your table' : 'Your tablemates',
          subtitle: past
              ? null
              : 'First names unlock 24 hours before the night.',
        ),
        const SizedBox(height: NytoSpace.sm),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: KeyedSubtree(
            key: ValueKey(
              loading ? 'l' : (error != null && reveal == null ? 'e' : '$_revealed'),
            ),
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _locked() {
    final opensAt = _opensAt;
    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const NytoIconTile(icon: Icons.lock_clock_rounded, accent: true),
              const SizedBox(width: NytoSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Still under wraps', style: NytoText.headline),
                    if (opensAt != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Unlocks ${NytoFormat.dayDate(opensAt)}, '
                        '${bookingClock(opensAt)}',
                        style: NytoText.footnote,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (opensAt != null) ...[
            const SizedBox(height: NytoSpace.md),
            BookingCountdown(
              target: opensAt,
              onDone: onRetry,
              builder: (left) => Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: NytoSpace.md,
                  vertical: NytoSpace.sm,
                ),
                decoration: BoxDecoration(
                  color: NytoColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(NytoRadius.sm),
                ),
                child: Row(
                  children: [
                    Text('Opens in', style: NytoText.footnote),
                    const Spacer(),
                    Text(
                      bookingLongCountdown(left),
                      style: NytoText.mono.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: NytoSpace.sm),
          Text(
            'Everyone at the table finds out at the same time. '
            'The table chat opens then too.',
            style: NytoText.caption.copyWith(color: NytoColors.subtext),
          ),
        ],
      ),
    );
  }

  Widget _unlocked() {
    final mates = _mates;
    final String headline;
    if (mates.isEmpty) {
      headline = past ? 'Just you on this booking' : 'Just you so far';
    } else if (mates.length == 1) {
      headline = 'You and ${mates.first}';
    } else if (mates.length == 2) {
      headline = '${mates[0]} and ${mates[1]}';
    } else {
      headline = '${mates[0]}, ${mates[1]} and ${mates.length - 2} more';
    }
    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mates.isNotEmpty) ...[
            _AvatarStack(names: mates),
            const SizedBox(height: NytoSpace.sm),
          ],
          Text(headline, style: NytoText.headline),
          const SizedBox(height: 4),
          Text(
            mates.isEmpty
                ? (past
                    ? 'No one else was booked at this table.'
                    : 'Seats stay open until the night, so others may still join.')
                : 'First names only. You’ll meet properly at the table.',
            style: NytoText.footnote,
          ),
          if (mates.isNotEmpty) ...[
            const SizedBox(height: NytoSpace.sm),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in mates)
                  NytoTag(m, icon: Icons.person_outline_rounded, dense: true),
              ],
            ),
          ],
          if (onOpenReveal != null || onOpenChat != null) ...[
            const SizedBox(height: NytoSpace.md),
            Row(
              children: [
                if (onOpenChat != null)
                  Expanded(
                    child: NytoButton.secondary(
                      label: 'Table chat',
                      icon: Icons.chat_bubble_outline_rounded,
                      size: NytoButtonSize.medium,
                      onPressed: onOpenChat,
                    ),
                  ),
                if (onOpenChat != null && onOpenReveal != null)
                  const SizedBox(width: NytoSpace.xs),
                if (onOpenReveal != null)
                  Expanded(
                    child: NytoButton.secondary(
                      label: 'Full reveal',
                      icon: Icons.auto_awesome_outlined,
                      size: NytoButtonSize.medium,
                      onPressed: onOpenReveal,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AvatarStack extends StatelessWidget {
  const _AvatarStack({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    const size = 40.0;
    const overlap = 12.0;
    final shown = names.take(5).toList();
    final extra = names.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return ExcludeSemantics(
      child: SizedBox(
        height: size,
        width: size + (count - 1) * (size - overlap),
        child: Stack(
          children: [
            for (var i = 0; i < count; i++)
              Positioned(
                left: i * (size - overlap),
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i.isEven ? NytoColors.ctaTint : NytoColors.surfaceSoft,
                    border: Border.all(
                      color: NytoColors.surfaceElevated,
                      width: 2,
                    ),
                  ),
                  child: Text(
                    i < shown.length
                        ? shown[i].characters.first.toUpperCase()
                        : '+$extra',
                    style: NytoText.title3.copyWith(
                      fontSize: i < shown.length ? 17 : 14,
                      color: NytoColors.ctaDeep,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// The night + cancel
// ═══════════════════════════════════════════════════════════════════════════

class _NightCard extends StatelessWidget {
  const _NightCard({
    required this.whenLine,
    required this.whenSub,
    required this.whereLine,
    required this.whereSub,
    required this.tableLine,
    required this.tableSub,
    required this.seatsLine,
    required this.moneyLine,
  });

  final String whenLine;
  final String whenSub;
  final String whereLine;
  final String whereSub;
  final String tableLine;
  final String tableSub;
  final String seatsLine;
  final String? moneyLine;

  @override
  Widget build(BuildContext context) {
    return NytoCard(
      padding: const EdgeInsets.symmetric(
        horizontal: NytoSpace.md,
        vertical: NytoSpace.xs,
      ),
      child: Column(
        children: [
          _row(Icons.calendar_today_rounded, whenSub, whenLine),
          const NytoDivider(indent: 50),
          _row(
            Icons.place_outlined,
            whereSub.isEmpty ? 'Where' : whereSub,
            whereLine,
          ),
          const NytoDivider(indent: 50),
          _row(Icons.table_restaurant_outlined, tableSub, tableLine),
          const NytoDivider(indent: 50),
          _row(
            Icons.receipt_long_outlined,
            seatsLine,
            moneyLine ?? 'Nothing charged',
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
      child: NytoInfoRow(icon: icon, label: label, value: value),
    );
  }
}

class _CancelBlock extends StatelessWidget {
  const _CancelBlock({
    required this.paid,
    required this.amount,
    required this.loading,
    required this.onCancel,
  });

  final bool paid;
  final int? amount;
  final bool loading;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final policy = paid
        ? 'Cancel any time before the night starts for a full refund'
            '${amount != null && amount! > 0 ? ' of ${NytoFormat.inr(amount!)}' : ''} '
            'to your original payment method.'
        : 'You haven’t been charged. Releasing the hold frees the seat for '
            'someone else.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NytoSectionHeader(
          title: paid ? 'Can’t make it?' : 'Changed your mind?',
          subtitle: policy,
        ),
        const SizedBox(height: NytoSpace.md),
        NytoButton.destructive(
          label: paid ? 'Cancel booking' : 'Release my hold',
          icon: Icons.close_rounded,
          loading: loading,
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _CancelDialog extends StatelessWidget {
  const _CancelDialog({required this.paid, required this.amount});

  final bool paid;
  final int? amount;

  @override
  Widget build(BuildContext context) {
    final refund = amount != null && amount! > 0
        ? '${NytoFormat.inr(amount!)} is refunded in full'
        : 'Your payment is refunded in full';
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      title: Text(
        paid ? 'Cancel this booking?' : 'Release this hold?',
        style: NytoText.title3,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            paid
                ? 'Your seat goes back to the table. $refund to your original '
                    'payment method. Banks usually take 5–7 working days to '
                    'show it.'
                : 'We’ll release the seat you’re holding. You haven’t been '
                    'charged.',
            style: NytoText.callout,
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoButton.destructive(
            label: paid ? 'Cancel booking' : 'Release hold',
            size: NytoButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: NytoSpace.xs),
          NytoButton.secondary(
            label: paid ? 'Keep my seat' : 'Keep holding',
            size: NytoButtonSize.medium,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Shared booking pieces (used by the Bookings tab too)
// ═══════════════════════════════════════════════════════════════════════════

/// Extra booking fields the domain model does not carry: hold start, ledger
/// payment state (for honest refund copy).
class BookingExtras {
  const BookingExtras({
    this.createdAt,
    this.paidAt,
    this.paymentStatus,
    this.paymentAmount,
    this.refundedAt,
  });

  final DateTime? createdAt;
  final DateTime? paidAt;

  /// `PENDING | CAPTURED | REFUNDED | FAILED`, or null when no payment row.
  final String? paymentStatus;
  final int? paymentAmount;
  final DateTime? refundedAt;

  /// Server hold for unpaid table seats (`PENDING_PAYMENT_TTL_MS`).
  static const holdWindow = Duration(minutes: 20);

  DateTime? get holdEndsAt => createdAt?.add(holdWindow);

  factory BookingExtras.fromJson(Map<String, dynamic> json) {
    DateTime? date(Object? raw) =>
        raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    final payment = json['payment'];
    final p = payment is Map<String, dynamic> ? payment : null;
    final amount = p?['amount'];
    return BookingExtras(
      createdAt: date(json['createdAt']),
      paidAt: date(json['paidAt']),
      paymentStatus: p?['status'] as String?,
      paymentAmount: amount is num ? amount.toInt() : null,
      refundedAt: date(p?['refundedAt']),
    );
  }
}

/// Seat subtotal + 5% GST, mirroring the server's `moneyFor`.
class BookingPricing {
  const BookingPricing({
    required this.seatSubtotal,
    required this.gst,
    required this.total,
  });

  final int seatSubtotal;
  final int gst;
  final int total;

  factory BookingPricing.forSeats(int seatPrice, int seats) {
    final subtotal = seatPrice * seats;
    final gst = (subtotal * 0.05).round();
    return BookingPricing(seatSubtotal: subtotal, gst: gst, total: subtotal + gst);
  }

  factory BookingPricing.fromJson(Map<String, dynamic> json) {
    int n(Object? v) => v is num ? v.toInt() : 0;
    return BookingPricing(
      seatSubtotal: n(json['seatSubtotal']),
      gst: n(json['gst']),
      total: n(json['total']),
    );
  }
}

/// Where a booking stands, from the guest's point of view.
enum BookingPhase {
  pending,
  holdLapsed,
  upcoming,
  live,
  past,
  attended,
  cancelledByYou,
  cancelledByNyto,
  holdExpired,
  noShow,
}

/// How long after the start time a confirmed seat still counts as
/// "happening now" (and keeps its entry code up front).
const kBookingLiveWindow = Duration(hours: 4);

BookingPhase bookingPhaseOf(
  BookingSummary b,
  BookingExtras extras, {
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final start = b.table?.startsAt;
  switch (b.status) {
    case 'PENDING_PAYMENT':
      final ends = extras.holdEndsAt;
      return ends != null && !t.isBefore(ends)
          ? BookingPhase.holdLapsed
          : BookingPhase.pending;
    case 'CONFIRMED':
      if (start == null || t.isBefore(start)) return BookingPhase.upcoming;
      if (t.isBefore(start.add(kBookingLiveWindow))) return BookingPhase.live;
      return BookingPhase.past;
    case 'ATTENDED':
      return BookingPhase.attended;
    case 'NO_SHOW':
      return BookingPhase.noShow;
    case 'CANCELLED':
      if (b.holdExpired) return BookingPhase.holdExpired;
      if (b.cancelledByUser) return BookingPhase.cancelledByYou;
      return BookingPhase.cancelledByNyto;
    default:
      return BookingPhase.upcoming;
  }
}

typedef BookingTag = ({String label, NytoTagTone tone, IconData icon});

/// Status pill for a phase: colour is always paired with a label and icon.
BookingTag bookingTagFor(BookingPhase phase) => switch (phase) {
      BookingPhase.pending => (
          label: 'Not paid',
          tone: NytoTagTone.outline,
          icon: Icons.schedule_rounded,
        ),
      BookingPhase.holdLapsed || BookingPhase.holdExpired => (
          label: 'Hold expired',
          tone: NytoTagTone.neutral,
          icon: Icons.timer_off_outlined,
        ),
      BookingPhase.upcoming => (
          label: 'Confirmed',
          tone: NytoTagTone.accent,
          icon: Icons.check_circle_rounded,
        ),
      BookingPhase.live => (
          label: 'Happening now',
          tone: NytoTagTone.ink,
          icon: Icons.radio_button_checked_rounded,
        ),
      BookingPhase.past => (
          label: 'Past',
          tone: NytoTagTone.neutral,
          icon: Icons.history_rounded,
        ),
      BookingPhase.attended => (
          label: 'Checked in',
          tone: NytoTagTone.accent,
          icon: Icons.how_to_reg_rounded,
        ),
      BookingPhase.cancelledByYou => (
          label: 'Cancelled',
          tone: NytoTagTone.danger,
          icon: Icons.close_rounded,
        ),
      BookingPhase.cancelledByNyto => (
          label: 'Cancelled',
          tone: NytoTagTone.danger,
          icon: Icons.event_busy_rounded,
        ),
      BookingPhase.noShow => (
          label: 'No-show',
          tone: NytoTagTone.danger,
          icon: Icons.person_off_outlined,
        ),
    };

/// Honest refund state for a cancelled booking, read from the payment ledger.
String? bookingRefundLine(BookingSummary b, BookingExtras x) {
  if (b.status != 'CANCELLED') return null;
  final amount = x.paymentAmount ?? b.amountPaid;
  final money = amount != null && amount > 0 ? NytoFormat.inr(amount) : null;
  switch (x.paymentStatus) {
    case 'REFUNDED':
      final when = x.refundedAt;
      return [
        money == null ? 'Refunded in full' : 'Refunded $money',
        if (when != null) NytoFormat.dayDate(when),
      ].join(' · ');
    case 'CAPTURED':
      return money == null
          ? 'Refund not processed yet · contact support'
          : '$money refund not processed yet · contact support';
    default:
      return 'Nothing was charged';
  }
}

String bookingDayOf(UpcomingTable t) {
  final start = t.startsAt;
  if (start != null) return '${start.toLocal().day}';
  final parts = t.dateLabel.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? '' : parts.first;
}

String bookingMonthOf(UpcomingTable t) {
  final start = t.startsAt;
  if (start != null) return NytoFormat.monthShort(start.toLocal()).toUpperCase();
  final parts = t.dateLabel.trim().split(RegExp(r'\s+'));
  return parts.length > 1 ? parts[1].toUpperCase() : '';
}

/// "8:05 PM"
String bookingClock(DateTime dt) {
  final d = dt.toLocal();
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// "14:05" — minutes:seconds for short holds.
String bookingClockCountdown(Duration d) {
  final s = d.isNegative ? Duration.zero : d;
  final m = s.inMinutes.toString().padLeft(2, '0');
  final sec = (s.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$sec';
}

/// "2d 04h 12m" over a day, "04:12:09" inside one.
String bookingLongCountdown(Duration d) {
  final s = d.isNegative ? Duration.zero : d;
  String two(int n) => n.toString().padLeft(2, '0');
  if (s.inDays >= 1) {
    return '${s.inDays}d ${two(s.inHours % 24)}h ${two(s.inMinutes % 60)}m';
  }
  return '${two(s.inHours)}:${two(s.inMinutes % 60)}:${two(s.inSeconds % 60)}';
}

/// Readable error text: API messages verbatim, timeouts explained.
String bookingErrorText(Object err) {
  if (err is TimeoutException) {
    return 'The connection timed out. Check your signal and try again.';
  }
  final text = err.toString().replaceFirst('Exception: ', '').trim();
  return text.isEmpty ? 'Something went wrong. Try again.' : text;
}

/// Ticks once a second until [target], then calls [onDone] once.
class BookingCountdown extends StatefulWidget {
  const BookingCountdown({
    super.key,
    required this.target,
    required this.builder,
    this.onDone,
  });

  final DateTime target;
  final Widget Function(Duration left) builder;
  final VoidCallback? onDone;

  @override
  State<BookingCountdown> createState() => _BookingCountdownState();
}

class _BookingCountdownState extends State<BookingCountdown> {
  Timer? _timer;
  bool _fired = false;

  Duration get _left => widget.target.difference(DateTime.now());

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant BookingCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      _fired = false;
      _start();
    }
  }

  void _start() {
    _timer?.cancel();
    if (_left.isNegative) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left.isNegative || _left == Duration.zero) {
        _timer?.cancel();
        if (!_fired) {
          _fired = true;
          widget.onDone?.call();
        }
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_left);
}

/// Big date tile: weekday / day / month.
class BookingDateBlock extends StatelessWidget {
  const BookingDateBlock({
    super.key,
    required this.weekday,
    required this.day,
    required this.month,
    this.muted = false,
    this.onDark = false,
  });

  final String weekday;
  final String day;
  final String month;
  final bool muted;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color top;
    final Color mid;
    final Color low;
    if (onDark) {
      bg = Colors.white.withValues(alpha: 0.1);
      top = Colors.white.withValues(alpha: 0.78);
      mid = Colors.white;
      low = Colors.white.withValues(alpha: 0.72);
    } else if (muted) {
      bg = NytoColors.surfaceSoft;
      top = NytoColors.subtext;
      mid = NytoColors.subtext;
      low = NytoColors.subtext;
    } else {
      bg = NytoColors.ctaTint;
      top = NytoColors.ctaDeep;
      mid = NytoColors.headline;
      low = NytoColors.ctaDeep;
    }
    return ExcludeSemantics(
      child: Container(
        width: 60,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(NytoRadius.input),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              weekday,
              style: NytoText.eyebrow.copyWith(
                fontSize: 10.5,
                letterSpacing: 1.1,
                color: top,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              day,
              style: NytoText.title1.copyWith(
                fontSize: 28,
                height: 1.0,
                color: mid,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              month,
              style: NytoText.eyebrow.copyWith(
                fontSize: 10.5,
                letterSpacing: 1.1,
                color: low,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ticket outline: rounded card with two half-circle notches cut out at the
/// tear line, [tearFromBottom] above the bottom edge. Real cut-outs, so the
/// ground (and its ambient bloom) shows through on any background.
class BookingTicketBorder extends ShapeBorder {
  const BookingTicketBorder({
    required this.tearFromBottom,
    this.radius = NytoRadius.card,
    this.notch = 10,
    this.side = BorderSide.none,
  });

  final double tearFromBottom;
  final double radius;
  final double notch;
  final BorderSide side;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final y = rect.bottom - tearFromBottom;
    final card = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final notches = Path()
      ..addOval(Rect.fromCircle(center: Offset(rect.left, y), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(rect.right, y), radius: notch));
    return Path.combine(PathOperation.difference, card, notches);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(
      getOuterPath(rect, textDirection: textDirection),
      side.toPaint(),
    );
  }

  @override
  ShapeBorder scale(double t) => BookingTicketBorder(
        tearFromBottom: tearFromBottom * t,
        radius: radius * t,
        notch: notch * t,
        side: side.scale(t),
      );
}

/// Dashed tear line between a ticket's body and its stub.
class BookingPerforation extends StatelessWidget {
  const BookingPerforation({super.key, this.onDark = false, this.inset = 18});

  final bool onDark;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: CustomPaint(
        size: const Size(double.infinity, 1.4),
        painter: _DashPainter(
          onDark ? Colors.white.withValues(alpha: 0.22) : NytoColors.borderStrong,
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    const dash = 5.0;
    const gap = 5.0;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}
