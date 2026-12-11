import 'package:flutter/foundation.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// A price breakdown in whole rupees.
///
/// The app builds one locally (see [PriceQuote.estimate]) so totals update
/// instantly as the guest changes their party, but only the server's quote
/// is ever charged: checkout always shows the one returned with the hold.
@immutable
class PriceQuote {
  const PriceQuote({
    required this.unitPrice,
    required this.seats,
    required this.subtotal,
    required this.discountPct,
    required this.discount,
    required this.holdFee,
    required this.gst,
    required this.total,
  });

  /// GST charged on every paid hold. Mirrors `GST_RATE` on the server.
  static const gstRate = 0.05;

  final int unitPrice;
  final int seats;

  /// unitPrice × seats, before the group offer.
  final int subtotal;
  final int discountPct;
  final int discount;

  /// Fee for locking a table's remaining seats.
  final int holdFee;
  final int gst;
  final int total;

  bool get isFree => total == 0;

  /// What the guest pays for the seats after the offer, before fee and tax.
  int get afterOffer => subtotal - discount;

  /// Mirrors `quote()` in the backend's `lib/pricing.ts`. Keep them in step;
  /// `price_quote_test.dart` pins the same figures as `pricing.test.ts`.
  factory PriceQuote.estimate({required int unitPrice, required int seats, required PartyOptions party, bool privateHold = false}) {
    if (seats < 1) throw RangeError.value(seats, 'seats', 'must be at least 1');
    if (unitPrice <= 0) {
      return PriceQuote(unitPrice: 0, seats: seats, subtotal: 0, discountPct: 0, discount: 0, holdFee: 0, gst: 0, total: 0);
    }
    final subtotal = unitPrice * seats;
    final pct = party.offerPctFor(seats);
    final discount = _round(subtotal * pct / 100);
    final holdFee = privateHold ? party.privateHoldFee : 0;
    final gst = _round((subtotal - discount + holdFee) * gstRate);
    return PriceQuote(
      unitPrice: unitPrice,
      seats: seats,
      subtotal: subtotal,
      discountPct: pct,
      discount: discount,
      holdFee: holdFee,
      gst: gst,
      total: subtotal - discount + holdFee + gst,
    );
  }

  /// The server's quote, from a hold response's `pricing` object. Accepts the
  /// legacy `{seatSubtotal, gst, total}` shape from older servers.
  factory PriceQuote.fromJson(Map<String, dynamic> j, {required int unitPrice, required int seats}) {
    int read(String key, [String? legacyKey]) {
      final v = j[key] ?? (legacyKey == null ? null : j[legacyKey]);
      return v is num ? v.round() : 0;
    }

    return PriceQuote(
      unitPrice: j['unitPrice'] is num ? (j['unitPrice'] as num).round() : unitPrice,
      seats: j['seats'] is num ? (j['seats'] as num).round() : seats,
      subtotal: read('subtotal', 'seatSubtotal'),
      discountPct: read('discountPct'),
      discount: read('discount'),
      holdFee: read('holdFee'),
      gst: read('gst'),
      total: read('total'),
    );
  }

  /// JavaScript's Math.round: halves round up, also for negatives.
  static int _round(num v) => (v + 0.5).floor();
}
