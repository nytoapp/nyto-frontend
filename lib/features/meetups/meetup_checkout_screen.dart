import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_pass_screen.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

class MeetupCheckoutScreen extends StatefulWidget {
  const MeetupCheckoutScreen({
    super.key,
    required this.meetup,
    required this.registrationId,
  });

  final Meetup meetup;
  final String registrationId;

  @override
  State<MeetupCheckoutScreen> createState() => _MeetupCheckoutScreenState();
}

class _MeetupCheckoutScreenState extends State<MeetupCheckoutScreen> {
  bool _paying = false;
  bool _loadingConfig = true;
  String _mode = 'stub';
  String? _error;
  Razorpay? _razorpay;
  Completer<PaymentSuccessResponse>? _checkoutCompleter;

  MeetupPricing get _pricing => widget.meetup.pricing;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _razorpay?.clear();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    try {
      final res = await bookingsApi.paymentConfig();
      if (!mounted) return;
      setState(() {
        _mode = (res['mode'] as String?) ?? 'stub';
        _loadingConfig = false;
      });
      if (_mode == 'razorpay') {
        _razorpay = Razorpay();
        _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, (res) {
          _checkoutCompleter?.complete(res as PaymentSuccessResponse);
        });
        _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, (res) {
          _checkoutCompleter?.completeError(Exception('Payment failed'));
        });
        _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, (_) {});
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingConfig = false;
        _error = 'Could not load payment settings';
      });
    }
  }

  Future<void> _pay() async {
    if (_paying) return;
    setState(() {
      _paying = true;
      _error = null;
    });
    try {
      if (_mode == 'razorpay') {
        final order = await meetupsApi.createRazorpayOrder(widget.registrationId);
        final completer = Completer<PaymentSuccessResponse>();
        _checkoutCompleter = completer;
        _razorpay!.open({
          'key': order['keyId'],
          'amount': order['amount'],
          'currency': order['currency'] ?? 'INR',
          'name': 'NYTO',
          'description': widget.meetup.title,
          'order_id': order['orderId'],
        });
        final success = await completer.future.timeout(
          const Duration(minutes: 5),
        );
        final confirmed = await meetupsApi.confirmRazorpay(
          registrationId: widget.registrationId,
          orderId: success.orderId ?? order['orderId'] as String,
          paymentId: success.paymentId ?? '',
          signature: success.signature ?? '',
        );
        await _openPass(confirmed);
      } else {
        final confirmed = await meetupsApi.stubPay(
          registrationId: widget.registrationId,
          method: 'UPI',
        );
        await _openPass(confirmed);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  Future<void> _openPass(Map<String, dynamic> confirmed) async {
    final regJson = confirmed['registration'];
    if (regJson is! Map<String, dynamic>) return;
    final meetupJson = regJson['meetup'];
    final meetup = meetupJson is Map<String, dynamic>
        ? Meetup.fromJson({
            ...meetupJson,
            'myRegistration': regJson,
          })
        : widget.meetup;
    final reg = MeetupRegistration.fromJson(regJson);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => MeetupPassScreen(meetup: meetup, registration: reg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NytoColors.brandInk,
      body: Stack(
        children: [
          const NytoAmbientField(intense: true),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: NytoColors.cream.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  Text(
                    'Confirm ticket',
                    style: GoogleFonts.dmSerifDisplay(
                      fontSize: 30,
                      color: NytoColors.cream,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.meetup.title,
                    style: GoogleFonts.dmSans(
                      color: NytoColors.cream.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 24),
                  NytoGlass.panel(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        _row('Ticket', '₹${_pricing.seatSubtotal}'),
                        _row('GST (5%)', '₹${_pricing.gst}'),
                        const Divider(height: 24, color: Color(0x22FFFFFF)),
                        _row('Total', '₹${_pricing.total}', bold: true),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      style: GoogleFonts.dmSans(
                        color: const Color(0xFFFF8A8A),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const Spacer(),
                  FilledButton(
                    onPressed: _loadingConfig || _paying ? null : _pay,
                    style: FilledButton.styleFrom(
                      backgroundColor: NytoColors.cta,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      _paying
                          ? 'Processing…'
                          : _mode == 'razorpay'
                              ? 'Pay ₹${_pricing.total}'
                              : 'Pay ₹${_pricing.total} (stub)',
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.dmSans(
                color: NytoColors.cream.withValues(alpha: 0.55),
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.dmSans(
              color: NytoColors.cream,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
