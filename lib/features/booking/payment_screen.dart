import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/booking_confirmed_screen.dart';
import 'package:nyto_app/features/home/home_table_cards.dart'
    show tableTypeIcon;
import 'package:razorpay_flutter/razorpay_flutter.dart';

enum PayMethod { upi, card }

/// Checkout — line items (seats × price, GST 5%, total), the seat hold
/// countdown, and Razorpay. Every Razorpay / API failure is shown verbatim
/// in an inline banner that stays until dismissed or retried.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({
    super.key,
    required this.table,
    required this.seatCount,
    required this.bookingId,
    required this.seatSubtotal,
    required this.gst,
    required this.total,
    this.holdExpiresAt,
    this.autoStart = false,
  });

  final UpcomingTable table;
  final int seatCount;
  final String bookingId;
  final int seatSubtotal;
  final int gst;
  final int total;

  /// When the PENDING_PAYMENT seat hold lapses (20 min after booking), if
  /// known. Drives a calm countdown and blocks paying on an expired hold.
  final DateTime? holdExpiresAt;

  /// Opens checkout straight away — used when the guest already confirmed
  /// on the previous screen (e.g. “Pay ₹… to confirm” in Bookings).
  final bool autoStart;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  PayMethod _method = PayMethod.upi;
  bool _paying = false;
  bool _loadingConfig = true;
  String _mode = 'stub'; // razorpay | stub
  String? _configError;

  /// Last payment failure, verbatim. Stays until retried or dismissed.
  String? _payError;
  String _payErrorTitle = 'Payment didn’t go through';
  bool _holdExpired = false;

  Razorpay? _razorpay;
  Completer<PaymentSuccessResponse>? _checkoutCompleter;
  bool _checkoutSucceeded = false;

  bool get _isRazorpay => _mode == 'razorpay';

  bool get _canPay =>
      !_loadingConfig && _configError == null && !_holdExpired && !_paying;

  @override
  void initState() {
    super.initState();
    final hold = widget.holdExpiresAt;
    _holdExpired = hold != null && !DateTime.now().isBefore(hold);
    _loadPaymentConfig().then((_) {
      if (mounted && widget.autoStart && !_holdExpired) _pay();
    });
  }

  @override
  void dispose() {
    _razorpay?.clear();
    super.dispose();
  }

  Future<void> _loadPaymentConfig() async {
    setState(() {
      _loadingConfig = true;
      _configError = null;
    });
    try {
      final res = await bookingsApi.paymentConfig().timeout(
        const Duration(seconds: 8),
      );
      if (!mounted) return;
      setState(() {
        _mode = (res['mode'] as String?) ?? 'stub';
        _loadingConfig = false;
      });
      if (_mode == 'razorpay' && _razorpay == null) {
        _razorpay = Razorpay();
        _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess);
        _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError);
        _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
      }
    } on TimeoutException {
      _setConfigError('The request timed out. Check your connection.');
    } catch (err) {
      _setConfigError(_errorText(err));
    }
  }

  void _setConfigError(String message) {
    if (!mounted) return;
    setState(() {
      _loadingConfig = false;
      _configError = message;
    });
  }

  void _onPaymentSuccess(PaymentSuccessResponse response) {
    if (_checkoutCompleter == null || _checkoutCompleter!.isCompleted) return;
    _checkoutSucceeded = true;
    _checkoutCompleter!.complete(response);
    _checkoutCompleter = null;
  }

  void _onPaymentError(PaymentFailureResponse response) {
    // Android often fires a cancel/error after a successful bank page.
    if (_checkoutSucceeded) return;
    if (_checkoutCompleter == null || _checkoutCompleter!.isCompleted) return;
    final code = response.code;
    final msg = _razorpayMessage(response.message);
    final failure = _RazorpayFailure(msg, cancelled: code == 2);
    if (code == 2 || msg.toLowerCase().contains('cancelled')) {
      // Delay a beat so a late SUCCESS can still win the race.
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        if (_checkoutSucceeded) return;
        if (_checkoutCompleter == null || _checkoutCompleter!.isCompleted) {
          return;
        }
        _checkoutCompleter!.completeError(
          _RazorpayFailure(msg, cancelled: true),
        );
        _checkoutCompleter = null;
      });
      return;
    }
    _checkoutCompleter!.completeError(failure);
    _checkoutCompleter = null;
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    // No-op — the guest continues in the wallet app; success/error still fire.
  }

  Future<void> _pay() async {
    if (!_canPay) return;
    setState(() {
      _paying = true;
      _payError = null;
    });

    try {
      if (widget.bookingId.startsWith('demo-')) {
        throw StateError('This is a demo booking and can’t be paid for.');
      }

      final String? checkInCode = _isRazorpay
          ? await _payWithRazorpay()
          : await _payWithStub();

      if (!mounted) return;
      _paid = true;
      setState(() => _paying = false);

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => BookingConfirmedScreen(
            table: widget.table,
            bookingId: widget.bookingId,
            amountPaid: widget.total,
            checkInCode: checkInCode,
          ),
        ),
        (route) => route.isFirst,
      );
    } on _RazorpayFailure catch (f) {
      _fail(
        f.message,
        title: f.cancelled ? 'Payment cancelled' : 'Payment didn’t go through',
      );
    } on TimeoutException {
      _fail(
        'We didn’t hear back in time. If you finished paying, check My '
        'bookings before trying again — your seat may already be confirmed.',
        title: 'Payment is taking too long',
      );
    } catch (err) {
      final text = _errorText(err);
      _fail(text.isEmpty ? 'Payment failed.' : text);
    }
  }

  void _fail(String message, {String title = 'Payment didn’t go through'}) {
    if (!mounted) return;
    setState(() {
      _paying = false;
      _payError = message;
      _payErrorTitle = title;
    });
  }

  Future<String?> _payWithStub() async {
    final res = await bookingsApi
        .pay(
          bookingId: widget.bookingId,
          method: _method == PayMethod.upi ? 'UPI' : 'CARD',
        )
        .timeout(const Duration(seconds: 8));
    return _extractCheckInCode(res);
  }

  Future<String?> _payWithRazorpay() async {
    final order = await bookingsApi
        .createRazorpayOrder(widget.bookingId)
        .timeout(const Duration(seconds: 12));

    final keyId = order['keyId'] as String?;
    final orderId = order['orderId'] as String?;
    final amount = order['amount'];
    if (keyId == null || orderId == null || amount == null) {
      throw StateError('Razorpay returned an incomplete order.');
    }

    final completer = Completer<PaymentSuccessResponse>();
    _checkoutCompleter = completer;
    _checkoutSucceeded = false;

    _razorpay!.open({
      'key': keyId,
      'amount': amount is int ? amount : int.tryParse('$amount') ?? amount,
      'currency': 'INR',
      'name': 'NYTO',
      'description':
          '${widget.seatCount == 1 ? 'Seat' : '${widget.seatCount} seats'}'
          ' · ${widget.table.weekday} ${widget.table.dateLabel}',
      'order_id': orderId,
      // Forest green — the one NYTO accent.
      'theme': {'color': '#2F5D45'},
      'retry': {'enabled': true, 'max_count': 1},
    });

    final success = await completer.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () {
        _checkoutCompleter = null;
        throw TimeoutException('Checkout timed out');
      },
    );

    final paymentId = success.paymentId;
    final signature = success.signature;
    final paidOrderId = success.orderId ?? orderId;
    if (paymentId == null ||
        paymentId.isEmpty ||
        signature == null ||
        signature.isEmpty) {
      throw StateError(
        'Incomplete Razorpay response (paymentId/signature missing)',
      );
    }

    final confirmed = await bookingsApi
        .confirmRazorpay(
          bookingId: widget.bookingId,
          orderId: paidOrderId,
          paymentId: paymentId,
          signature: signature,
        )
        .timeout(const Duration(seconds: 12));

    return _extractCheckInCode(confirmed);
  }

  String? _extractCheckInCode(Map<String, dynamic> res) {
    var code = res['checkInCode'] as String?;
    final booking = res['booking'];
    if (code == null && booking is Map<String, dynamic>) {
      code = booking['checkInCode'] as String?;
    }
    return code;
  }

  bool _paid = false;

  /// Leaving a fresh checkout gives the seats back straight away, so the
  /// table never shows them as taken by someone who walked away. A resumed
  /// "Finish payment" keeps its booking: the guest chose to come back to it.
  void _releaseHoldOnLeave() {
    if (_paid || widget.autoStart || widget.bookingId.startsWith('demo-')) {
      return;
    }
    unawaited(
      bookingsApi.cancel(widget.bookingId).then((_) {}, onError: (_) {}),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = widget.table;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);

    return PopScope(
      // Don't let a back swipe orphan an open Razorpay sheet mid-payment.
      canPop: !_paying,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _releaseHoldOnLeave();
      },
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.gutter - 2,
                  NytoSpace.xxs,
                  NytoSpace.gutter,
                  0,
                ),
                child: Row(
                  children: [
                    NytoBackButton(
                      onPressed: _paying
                          ? () {}
                          : () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    if (widget.holdExpiresAt != null)
                      SeatHoldTimer(
                        expiresAt: widget.holdExpiresAt!,
                        onExpired: () {
                          if (mounted && !_holdExpired) {
                            setState(() => _holdExpired = true);
                          }
                        },
                      ),
                  ],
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
                    reveal(
                      0,
                      const NytoScreenTitle(
                        eyebrow: 'Checkout',
                        title: 'Confirm and pay.',
                        subtitle:
                            'Your seat is confirmed the moment payment '
                            'goes through.',
                      ),
                    ),
                    const SizedBox(height: NytoSpace.xl),
                    reveal(1, _TableSummary(table: t, seats: widget.seatCount)),
                    const SizedBox(height: NytoSpace.md),
                    reveal(
                      2,
                      _PriceCard(
                        seatPrice: t.priceInr,
                        seats: widget.seatCount,
                        subtotal: widget.seatSubtotal,
                        gst: widget.gst,
                        total: widget.total,
                      ),
                    ),
                    const SizedBox(height: NytoSpace.section),
                    reveal(3, _methodSection()),
                    const SizedBox(height: NytoSpace.xl),
                    reveal(4, _policy(t)),
                  ],
                ),
              ),
              _PayBar(
                total: widget.total,
                seats: widget.seatCount,
                label: _holdExpired
                    ? 'Hold expired'
                    : _paying
                    ? (_isRazorpay ? 'Opening Razorpay' : 'Processing')
                    : 'Pay ${NytoFormat.inr(widget.total)}',
                loading: _paying,
                onPressed: _canPay ? _pay : null,
                banner: _banner(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The one banner above the pay button: expired hold, else the last
  /// payment error (verbatim).
  Widget? _banner() {
    if (_holdExpired) {
      return NytoErrorBanner(
        title: 'Your seat hold expired',
        message:
            'Seats are held for 20 minutes while you pay. Go back to the '
            'table and reserve again — nothing was charged for this hold.',
      );
    }
    final err = _payError;
    if (err == null) return null;
    return NytoErrorBanner(
      title: _payErrorTitle,
      message: err,
      onDismiss: () => setState(() => _payError = null),
      onRetry: _canPay ? _pay : null,
    );
  }

  Widget _methodSection() {
    if (_loadingConfig) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NytoSkeleton(width: 120, height: 14),
          SizedBox(height: NytoSpace.sm),
          NytoSkeleton(height: 72, radius: NytoRadius.card),
        ],
      );
    }
    if (_configError != null) {
      return NytoErrorBanner(
        title: 'Payments couldn’t load',
        message: _configError!,
        onRetry: _loadPaymentConfig,
      );
    }
    if (_isRazorpay) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NytoSectionHeader(title: 'Pay with'),
          const SizedBox(height: NytoSpace.sm),
          NytoCard(
            padding: const EdgeInsets.all(NytoSpace.md),
            child: Row(
              children: [
                const NytoIconTile(
                  icon: Icons.account_balance_wallet_outlined,
                  accent: true,
                ),
                const SizedBox(width: NytoSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'UPI, card or netbanking',
                        style: NytoText.bodyStrong,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Choose in Razorpay’s secure checkout.',
                        style: NytoText.footnote,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: NytoColors.muted,
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: NytoSectionHeader(title: 'Pay with')),
            NytoTag(
              'Test mode',
              tone: NytoTagTone.outline,
              icon: Icons.science_outlined,
              dense: true,
            ),
          ],
        ),
        const SizedBox(height: NytoSpace.sm),
        Row(
          children: [
            NytoChip(
              label: 'UPI',
              icon: Icons.smartphone_outlined,
              selected: _method == PayMethod.upi,
              onTap: () => setState(() => _method = PayMethod.upi),
            ),
            const SizedBox(width: NytoSpace.xs),
            NytoChip(
              label: 'Card',
              icon: Icons.credit_card_rounded,
              selected: _method == PayMethod.card,
              onTap: () => setState(() => _method = PayMethod.card),
            ),
          ],
        ),
        const SizedBox(height: NytoSpace.sm),
        Text(
          'Payments aren’t connected on this server, so your seat confirms '
          'without charging you.',
          style: NytoText.footnote,
        ),
      ],
    );
  }

  Widget _policy(UpcomingTable t) {
    final lines = <(IconData, String)>[
      (Icons.undo_rounded, 'Cancel before the night starts for a refund.'),
      if (t.paymentType == TablePaymentType.payOwnBill)
        (
          Icons.receipt_long_outlined,
          'This seat price reserves your place. Food is ordered and paid for '
              'at the venue.',
        )
      else
        (
          Icons.restaurant_menu_rounded,
          'All-inclusive: the set menu is covered. Nothing to split later.',
        ),
      (
        Icons.qr_code_2_rounded,
        'You’ll get an entry code to show at the door.',
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          if (i > 0) const SizedBox(height: NytoSpace.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(lines[i].$1, size: 18, color: NytoColors.subtext),
              const SizedBox(width: NytoSpace.sm),
              Expanded(child: Text(lines[i].$2, style: NytoText.footnote)),
            ],
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Seat hold countdown — shared with the invite step
// ═══════════════════════════════════════════════════════════════════════════

/// Calm "Seat held · 18:42" pill for a PENDING_PAYMENT hold. Turns to a
/// danger tag when it lapses and calls [onExpired] once.
class SeatHoldTimer extends StatefulWidget {
  const SeatHoldTimer({super.key, required this.expiresAt, this.onExpired});

  final DateTime expiresAt;
  final VoidCallback? onExpired;

  @override
  State<SeatHoldTimer> createState() => _SeatHoldTimerState();
}

class _SeatHoldTimerState extends State<SeatHoldTimer> {
  Timer? _timer;
  late Duration _left;
  bool _notified = false;

  @override
  void initState() {
    super.initState();
    _left = _compute();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (_left == Duration.zero) _notify();
  }

  Duration _compute() {
    final d = widget.expiresAt.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _left = _compute());
    if (_left == Duration.zero) {
      _timer?.cancel();
      _notify();
    }
  }

  void _notify() {
    if (_notified) return;
    _notified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onExpired?.call();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_left == Duration.zero) {
      return const NytoTag(
        'Hold expired',
        tone: NytoTagTone.danger,
        icon: Icons.timer_off_outlined,
      );
    }
    final m = _left.inMinutes.toString().padLeft(2, '0');
    final s = (_left.inSeconds % 60).toString().padLeft(2, '0');
    return Semantics(
      label: 'Seat held for ${_left.inMinutes + 1} more minutes',
      excludeSemantics: true,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: NytoSpace.sm),
        decoration: BoxDecoration(
          color: NytoColors.ctaTint,
          borderRadius: BorderRadius.circular(NytoRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.timer_outlined,
              size: 15,
              color: NytoColors.ctaDeep,
            ),
            const SizedBox(width: 6),
            Text(
              'Seat held · ',
              style: NytoText.label.copyWith(color: NytoColors.ctaDeep),
            ),
            Text(
              '$m:$s',
              style: NytoText.mono.copyWith(
                color: NytoColors.ctaDeep,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _TableSummary extends StatelessWidget {
  const _TableSummary({required this.table, required this.seats});

  final UpcomingTable table;
  final int seats;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final venue = (t.venueName?.trim().isNotEmpty ?? false)
        ? t.venueName!
        : t.area;
    final parts = t.dateLabel.trim().split(RegExp(r'\s+'));
    final day = parts.isNotEmpty ? parts.first : '';
    final month = parts.length > 1 ? parts[1].toUpperCase() : '';

    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.md),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 64,
            decoration: BoxDecoration(
              gradient: NytoGradients.ticket,
              borderRadius: BorderRadius.circular(NytoRadius.sm + 2),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  t.weekday.toUpperCase(),
                  style: NytoText.eyebrow.copyWith(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                Text(day, style: NytoText.figure.copyWith(color: Colors.white)),
                Text(
                  month,
                  style: NytoText.eyebrow.copyWith(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: NytoSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  venue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NytoText.headline,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    t.mealLabel,
                    NytoFormat.time(t.timeLabel),
                    if (!venue.toLowerCase().contains(t.area.toLowerCase()))
                      t.area,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NytoText.footnote,
                ),
                const SizedBox(height: NytoSpace.xs),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    NytoTag(
                      t.tableTypeLabel,
                      icon: tableTypeIcon(t.tableType),
                      dense: true,
                    ),
                    NytoTag(
                      seats == 1 ? '1 seat' : '$seats seats',
                      icon: Icons.event_seat_outlined,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.seatPrice,
    required this.seats,
    required this.subtotal,
    required this.gst,
    required this.total,
  });

  final int seatPrice;
  final int seats;
  final int subtotal;
  final int gst;
  final int total;

  @override
  Widget build(BuildContext context) {
    return NytoCard(
      padding: const EdgeInsets.all(NytoSpace.lg),
      child: Column(
        children: [
          _MoneyRow(
            label:
                '${NytoFormat.inr(seatPrice)} × $seats '
                '${seats == 1 ? 'seat' : 'seats'}',
            value: NytoFormat.inr(subtotal),
          ),
          const SizedBox(height: NytoSpace.sm),
          _MoneyRow(label: 'GST (5%)', value: NytoFormat.inr(gst)),
          const SizedBox(height: NytoSpace.md),
          const NytoDivider(),
          const SizedBox(height: NytoSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('Total (INR)', style: NytoText.bodyStrong)),
              Text(NytoFormat.inr(total), style: NytoText.figure),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: NytoText.callout)),
        Text(value, style: NytoText.body),
      ],
    );
  }
}

class _PayBar extends StatelessWidget {
  const _PayBar({
    required this.total,
    required this.seats,
    required this.label,
    required this.loading,
    required this.onPressed,
    required this.banner,
  });

  final int total;
  final int seats;
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: banner == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: NytoSpace.sm),
                    child: banner,
                  ),
          ),
          NytoButton(
            label: label,
            icon: loading ? null : Icons.lock_outline_rounded,
            loading: loading,
            onPressed: onPressed,
          ),
          const SizedBox(height: NytoSpace.xs),
          Text(
            'Secure checkout · ${seats == 1 ? '1 seat' : '$seats seats'}, '
            'GST included',
            textAlign: TextAlign.center,
            style: NytoText.caption,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Errors
// ═══════════════════════════════════════════════════════════════════════════

class _RazorpayFailure implements Exception {
  const _RazorpayFailure(this.message, {this.cancelled = false});

  final String message;
  final bool cancelled;

  @override
  String toString() => message;
}

/// Razorpay sometimes sends its error as a JSON string; pull out its own
/// `description` text. Anything else is passed through untouched.
String _razorpayMessage(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return 'Payment cancelled';
  if (text.startsWith('{')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final error = decoded['error'];
        final description = error is Map
            ? error['description']
            : decoded['description'];
        if (description is String && description.trim().isNotEmpty) {
          final reason = error is Map ? error['reason'] : null;
          return reason is String && reason.trim().isNotEmpty
              ? '${description.trim()} ($reason)'
              : description.trim();
        }
      }
    } catch (_) {}
  }
  return text;
}

/// API messages pass through verbatim; Dart wrappers are stripped.
String _errorText(Object err) => err
    .toString()
    .replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '')
    .trim();
