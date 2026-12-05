import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_pass_screen.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Raised when Razorpay's sheet reports a failure. Carries Razorpay's own
/// message so it can be shown verbatim.
class _RazorpayFailure implements Exception {
  const _RazorpayFailure(this.message, this.code);

  final String message;
  final int? code;

  bool get cancelled => code == Razorpay.PAYMENT_CANCELLED;
}

class MeetupCheckoutScreen extends StatefulWidget {
  const MeetupCheckoutScreen({
    super.key,
    required this.meetup,
    required this.registrationId,
    this.holdExpiresAt,
  });

  final Meetup meetup;
  final String registrationId;

  /// When the server releases the `PENDING_PAYMENT` spot (15 min hold).
  final DateTime? holdExpiresAt;

  @override
  State<MeetupCheckoutScreen> createState() => _MeetupCheckoutScreenState();
}

class _MeetupCheckoutScreenState extends State<MeetupCheckoutScreen> {
  bool _paying = false;
  bool _loadingConfig = true;
  String? _mode;
  String? _configError;
  String? _errorTitle;
  String? _error;
  Razorpay? _razorpay;
  Completer<PaymentSuccessResponse>? _checkoutCompleter;
  Timer? _ticker;
  Duration? _remaining;

  MeetupPricing get _pricing => widget.meetup.pricing;
  bool get _expired => _remaining != null && _remaining! <= Duration.zero;

  @override
  void initState() {
    super.initState();
    _loadConfig();
    _tick();
    if (widget.holdExpiresAt != null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _razorpay?.clear();
    super.dispose();
  }

  void _tick() {
    final until = widget.holdExpiresAt;
    if (until == null) return;
    final left = until.difference(DateTime.now());
    if (!mounted) return;
    setState(() => _remaining = left.isNegative ? Duration.zero : left);
    if (left <= Duration.zero) _ticker?.cancel();
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loadingConfig = true;
      _configError = null;
    });
    try {
      final res = await bookingsApi.paymentConfig();
      if (!mounted) return;
      final mode = (res['mode'] as String?) ?? 'stub';
      if (mode == 'razorpay' && _razorpay == null) {
        _razorpay = Razorpay()
          ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (Object? res) {
            final c = _checkoutCompleter;
            if (c != null && !c.isCompleted) {
              c.complete(res as PaymentSuccessResponse);
            }
          })
          ..on(Razorpay.EVENT_PAYMENT_ERROR, (Object? res) {
            final c = _checkoutCompleter;
            if (c == null || c.isCompleted) return;
            final failure = res is PaymentFailureResponse ? res : null;
            final msg = failure?.message?.trim();
            c.completeError(
              _RazorpayFailure(
                msg == null || msg.isEmpty
                    ? 'Razorpay reported an error (code ${failure?.code ?? 'unknown'}).'
                    : msg,
                failure?.code,
              ),
            );
          })
          ..on(Razorpay.EVENT_EXTERNAL_WALLET, (_) {});
      }
      setState(() {
        _mode = mode;
        _loadingConfig = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingConfig = false;
        _configError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingConfig = false;
        _configError =
            'We couldn’t load payment options. Check your connection and try again.';
      });
    }
  }

  String get _holdLeft {
    final r = _remaining;
    if (r == null) return '';
    final m = r.inMinutes;
    final s = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _pay() async {
    if (_paying || _mode == null || _expired) return;
    setState(() {
      _paying = true;
      _error = null;
      _errorTitle = null;
    });
    try {
      final Map<String, dynamic> confirmed;
      if (_mode == 'razorpay') {
        final order = await meetupsApi.createRazorpayOrder(
          widget.registrationId,
        );
        final completer = Completer<PaymentSuccessResponse>();
        _checkoutCompleter = completer;
        _razorpay!.open({
          'key': order['keyId'],
          'amount': order['amount'],
          'currency': order['currency'] ?? 'INR',
          'name': 'NYTO',
          'description': widget.meetup.title,
          'order_id': order['orderId'],
          'theme': {'color': _hex(NytoColors.primaryCta)},
        });
        final success = await completer.future.timeout(
          const Duration(minutes: 10),
        );
        confirmed = await meetupsApi.confirmRazorpay(
          registrationId: widget.registrationId,
          orderId: success.orderId ?? order['orderId'] as String,
          paymentId: success.paymentId ?? '',
          signature: success.signature ?? '',
        );
      } else {
        confirmed = await meetupsApi.stubPay(
          registrationId: widget.registrationId,
          method: 'UPI',
        );
      }
      await _openPass(confirmed);
    } on _RazorpayFailure catch (e) {
      _fail(
        e.cancelled ? 'Payment cancelled' : 'Payment didn’t go through',
        e.message,
      );
    } on TimeoutException {
      _fail(
        'Payment timed out',
        'We didn’t hear back from Razorpay. If money left your account, contact NYTO support before paying again.',
      );
    } on ApiException catch (e) {
      _fail('Payment didn’t go through', e.message);
    } catch (e) {
      _fail(
        'Payment didn’t go through',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      _checkoutCompleter = null;
      if (mounted) setState(() => _paying = false);
    }
  }

  void _fail(String title, String message) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _errorTitle = title;
      _error = _remaining != null && !_expired
          ? '$message\nYour spot is still held for $_holdLeft.'
          : message;
    });
  }

  Future<void> _openPass(Map<String, dynamic> confirmed) async {
    final regJson = confirmed['registration'];
    if (regJson is! Map<String, dynamic>) {
      _fail(
        'Payment received — pass not loaded',
        'Your payment went through but we couldn’t load your pass. Open the meetup again to see it.',
      );
      return;
    }
    final meetupJson = regJson['meetup'];
    final meetup = meetupJson is Map<String, dynamic>
        ? Meetup.fromJson({...meetupJson, 'myRegistration': regJson})
        : widget.meetup;
    final reg = MeetupRegistration.fromJson(regJson);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => MeetupPassScreen(
          meetup: meetup,
          registration: reg,
          justBooked: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meetup;
    final start = m.startsAt.toLocal();
    final bottom = MediaQuery.paddingOf(context).bottom;
    final testMode = _mode != null && _mode != 'razorpay';
    final reduce = MediaQuery.disableAnimationsOf(context);

    Widget reveal(int i, Widget child) =>
        reduce ? child : NytoReveal(index: i, child: child);

    return PopScope(
      canPop: !_paying,
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.sm,
                  NytoSpace.xxs,
                  NytoSpace.gutter,
                  0,
                ),
                child: Row(
                  children: [
                    NytoBackButton(onPressed: _paying ? () {} : null),
                    const Spacer(),
                    if (testMode)
                      const NytoTag(
                        'Test mode',
                        tone: NytoTagTone.outline,
                        dense: true,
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
                        title: 'Confirm your ticket',
                        subtitle:
                            'One ticket, one spot. Paid securely through Razorpay.',
                      ),
                    ),
                    const SizedBox(height: NytoSpace.xl),
                    if (widget.holdExpiresAt != null) ...[
                      reveal(1, _HoldCard(left: _holdLeft, expired: _expired)),
                      const SizedBox(height: NytoSpace.md),
                    ],
                    reveal(
                      2,
                      NytoCard(
                        padding: const EdgeInsets.all(NytoSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((m.groupName ?? '').isNotEmpty) ...[
                              Text(
                                m.groupName!.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NytoText.eyebrow,
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(m.title, style: NytoText.title3),
                            const SizedBox(height: NytoSpace.sm),
                            _MetaLine(
                              icon: Icons.calendar_today_rounded,
                              text:
                                  '${NytoFormat.dayDate(start)} · ${_clock(start)}',
                            ),
                            if (m.publicLocation.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _MetaLine(
                                icon: Icons.location_on_outlined,
                                text: m.publicLocation,
                              ),
                            ],
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: NytoSpace.md,
                              ),
                              child: NytoDivider(),
                            ),
                            _Line(
                              '1 ticket',
                              NytoFormat.inr(_pricing.seatSubtotal),
                            ),
                            const SizedBox(height: NytoSpace.xs),
                            _Line('GST (5%)', NytoFormat.inr(_pricing.gst)),
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: NytoSpace.md,
                              ),
                              child: NytoDivider(),
                            ),
                            MergeSemantics(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Total',
                                      style: NytoText.bodyStrong,
                                    ),
                                  ),
                                  Text(
                                    NytoFormat.inr(_pricing.total),
                                    style: NytoText.figure.copyWith(
                                      fontSize: 28,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: NytoSpace.md),
                    if (_configError != null) ...[
                      NytoErrorBanner(
                        title: 'Payments unavailable',
                        message: _configError!,
                        onRetry: _loadConfig,
                      ),
                      const SizedBox(height: NytoSpace.md),
                    ],
                    if (_error != null) ...[
                      NytoErrorBanner(
                        title: _errorTitle,
                        message: _error!,
                        onDismiss: () => setState(() {
                          _error = null;
                          _errorTitle = null;
                        }),
                      ),
                      const SizedBox(height: NytoSpace.md),
                    ],
                    reveal(
                      3,
                      Column(
                        children: [
                          const _Assurance(
                            icon: Icons.lock_outline_rounded,
                            text:
                                'Pay with UPI or card. NYTO never sees your card details.',
                          ),
                          const SizedBox(height: NytoSpace.sm),
                          const _Assurance(
                            icon: Icons.confirmation_number_outlined,
                            text:
                                'Your pass, entry code and the exact spot appear right after payment.',
                          ),
                          const SizedBox(height: NytoSpace.sm),
                          const _Assurance(
                            icon: Icons.info_outline_rounded,
                            text:
                                'Meetup tickets can’t be refunded in the app yet. For help, contact NYTO support.',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  NytoSpace.gutter,
                  NytoSpace.sm,
                  NytoSpace.gutter,
                  NytoSpace.sm + bottom,
                ),
                decoration: const BoxDecoration(
                  color: NytoColors.surfaceElevated,
                  border: Border(top: BorderSide(color: NytoColors.border)),
                  boxShadow: NytoShadow.float,
                ),
                child: _expired
                    ? NytoButton.secondary(
                        label: 'Back to meetup',
                        onPressed: () => Navigator.of(context).pop(),
                      )
                    : NytoButton(
                        label: _loadingConfig
                            ? 'Loading payment options…'
                            : 'Pay ${NytoFormat.inr(_pricing.total)}',
                        icon: _loadingConfig ? null : Icons.lock_rounded,
                        loading: _paying,
                        onPressed: _loadingConfig || _mode == null
                            ? null
                            : _pay,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

String _clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

class _HoldCard extends StatelessWidget {
  const _HoldCard({required this.left, required this.expired});

  final String left;
  final bool expired;

  @override
  Widget build(BuildContext context) {
    if (expired) {
      return const NytoErrorBanner(
        title: 'Your hold has expired',
        message:
            'We released the spot so someone else could take it. Go back and register again — if spots are open, you’ll get a fresh 15 minutes.',
      );
    }
    return Semantics(
      label: 'Your spot is held for $left minutes',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(NytoSpace.md, 14, NytoSpace.md, 14),
        decoration: BoxDecoration(
          color: NytoColors.ctaTint,
          borderRadius: BorderRadius.circular(NytoRadius.input),
        ),
        child: Row(
          children: [
            const Icon(Icons.timer_outlined, size: 22, color: NytoColors.cta),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your spot is held',
                    style: NytoText.bodyStrong.copyWith(
                      color: NytoColors.ctaDeep,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pay before the timer ends to keep it.',
                    style: NytoText.footnote.copyWith(
                      color: NytoColors.ctaDeep,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Text(
              left,
              style: NytoText.code.copyWith(
                fontSize: 22,
                letterSpacing: 1,
                color: NytoColors.ctaDeep,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: NytoColors.muted),
        const SizedBox(width: NytoSpace.xs),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: NytoText.footnote,
          ),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(child: Text(label, style: NytoText.callout)),
          Text(value, style: NytoText.body),
        ],
      ),
    );
  }
}

class _Assurance extends StatelessWidget {
  const _Assurance({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: NytoColors.muted),
        ),
        const SizedBox(width: NytoSpace.sm),
        Expanded(child: Text(text, style: NytoText.footnote)),
      ],
    );
  }
}
