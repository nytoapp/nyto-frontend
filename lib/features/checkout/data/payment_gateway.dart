import 'dart:async';
import 'dart:convert';

import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Why a payment didn't complete. [message] is safe to show as-is.
class PaymentFailure implements Exception {
  const PaymentFailure(this.message, {this.cancelled = false, this.mayHaveCharged = false});

  final String message;

  /// The guest closed the payment sheet themselves.
  final bool cancelled;

  /// We lost track after the bank step: the guest may have paid.
  final bool mayHaveCharged;

  @override
  String toString() => message;
}

/// Takes payment for a [PlanHold], through Razorpay when the server has keys
/// or the server's development stub otherwise. One gateway per checkout
/// screen; call [dispose] with it.
class PaymentGateway {
  PaymentGateway();

  static const _apiTimeout = Duration(seconds: 12);
  static const _sheetTimeout = Duration(minutes: 5);

  Razorpay? _razorpay;
  Completer<PaymentSuccessResponse>? _pending;
  bool _succeeded = false;
  String? _mode;

  /// Pays and returns the venue check-in code, when the server sends one.
  Future<String?> pay(PlanHold hold) async {
    _mode ??= (await bookingsApi.paymentConfig().timeout(_apiTimeout))['mode'] as String? ?? 'stub';
    try {
      return _mode == 'razorpay' ? await _razorpayPay(hold) : await _stubPay(hold);
    } on TimeoutException {
      throw const PaymentFailure(
        'We didn’t hear back in time. If you finished paying, check Passes before trying again.',
        mayHaveCharged: true,
      );
    }
  }

  void dispose() {
    _razorpay?.clear();
    _razorpay = null;
  }

  Future<String?> _stubPay(PlanHold h) async {
    final res = await switch (h.source) {
      PlanSource.table => bookingsApi.pay(bookingId: h.id, method: 'UPI'),
      PlanSource.meetup => meetupsApi.stubPay(registrationId: h.id, method: 'UPI'),
    }.timeout(_apiTimeout);
    return _checkInCode(res);
  }

  Future<String?> _razorpayPay(PlanHold h) async {
    final order = await switch (h.source) {
      PlanSource.table => bookingsApi.createRazorpayOrder(h.id),
      PlanSource.meetup => meetupsApi.createRazorpayOrder(h.id),
    }.timeout(_apiTimeout);
    final keyId = order['keyId'] as String?;
    final orderId = order['orderId'] as String?;
    final amount = order['amount'];
    if (keyId == null || orderId == null || amount is! num) {
      throw const PaymentFailure('Payment couldn’t start: the order was incomplete. Please try again.');
    }

    final rp = _razorpay ??= Razorpay()
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess)
      ..on(Razorpay.EVENT_PAYMENT_ERROR, _onError)
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, (_) {});
    final pending = _pending = Completer<PaymentSuccessResponse>();
    _succeeded = false;
    final seats = h.selection.seats;
    rp.open({
      'key': keyId,
      'amount': amount.round(),
      'currency': 'INR',
      'name': 'NYTO',
      'description': '${h.plan.title} · ${seats == 1 ? '1 spot' : '$seats spots'}',
      'order_id': orderId,
      // The server sends what it already knows, so the sheet doesn't ask again.
      if (order['prefill'] case final Map<String, dynamic> prefill when prefill.isNotEmpty) 'prefill': prefill,
      'theme': {'color': '#E85D3F'},
      'retry': {'enabled': true, 'max_count': 1},
    });

    final success = await pending.future.timeout(_sheetTimeout);
    final paymentId = success.paymentId;
    final signature = success.signature;
    if (paymentId == null || paymentId.isEmpty || signature == null || signature.isEmpty) {
      throw const PaymentFailure(
        'Razorpay didn’t confirm the payment. If you were charged, it will be matched or refunded automatically.',
        mayHaveCharged: true,
      );
    }
    final paidOrder = success.orderId ?? orderId;
    final confirmed = await switch (h.source) {
      PlanSource.table => bookingsApi.confirmRazorpay(bookingId: h.id, orderId: paidOrder, paymentId: paymentId, signature: signature),
      PlanSource.meetup => meetupsApi.confirmRazorpay(registrationId: h.id, orderId: paidOrder, paymentId: paymentId, signature: signature),
    }.timeout(_apiTimeout);
    return _checkInCode(confirmed);
  }

  void _onSuccess(PaymentSuccessResponse r) {
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    _succeeded = true;
    pending.complete(r);
  }

  void _onError(PaymentFailureResponse r) {
    // Android sometimes reports a cancel just after a successful bank page.
    if (_succeeded) return;
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    final message = razorpayMessage(r.message);
    final cancelled = r.code == Razorpay.PAYMENT_CANCELLED || message.toLowerCase().contains('cancel');
    if (!cancelled) {
      pending.completeError(PaymentFailure(message));
      return;
    }
    // Give a late success a moment to win the race before reporting a cancel.
    Future<void>.delayed(const Duration(milliseconds: 800), () {
      if (_succeeded || pending.isCompleted) return;
      pending.completeError(const PaymentFailure('Payment cancelled. Your spots are still held.', cancelled: true));
    });
  }

  static String? _checkInCode(Map<String, dynamic> res) {
    if (res['checkInCode'] case final String code) return code;
    for (final key in const ['booking', 'registration']) {
      if (res[key] case {'checkInCode': final String code}) return code;
    }
    return null;
  }
}

/// Razorpay sometimes reports errors as a JSON string; pull out its own
/// description. Anything else is passed through.
String razorpayMessage(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return 'Payment cancelled';
  if (!text.startsWith('{')) return text;
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      final error = decoded['error'];
      final description = error is Map ? error['description'] : decoded['description'];
      if (description is String && description.trim().isNotEmpty) return description.trim();
    }
  } catch (_) {}
  return text;
}
