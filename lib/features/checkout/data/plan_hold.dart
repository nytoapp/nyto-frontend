import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/features/checkout/data/price_quote.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// What the guest picked on the party-size screen.
enum PartyMode {
  solo('Solo', 1),
  duo('Duo', 2),
  couple('Couple', 2),
  squad('Squad', 3);

  const PartyMode(this.label, this.minSeats);
  final String label;
  final int minSeats;
}

@immutable
class PartySelection {
  const PartySelection({required this.mode, required this.seats, this.lockRemaining = false}) : assert(seats >= 1);

  final PartyMode mode;
  final int seats;

  /// Close the table's remaining seats to strangers (squads only).
  final bool lockRemaining;

  /// The table `bookingType` the server expects for this selection.
  String get tableBookingType => switch (mode) {
    PartyMode.solo => 'SOLO',
    PartyMode.couple => 'COUPLE',
    PartyMode.duo || PartyMode.squad => 'GROUP',
  };
}

/// Seats held for the guest. Paid plans wait in PENDING_PAYMENT until
/// [expiresAt]; free plans are confirmed the moment they're held.
@immutable
class PlanHold {
  const PlanHold({
    required this.plan,
    required this.selection,
    required this.id,
    required this.quote,
    required this.confirmed,
    this.expiresAt,
    this.checkInCode,
  });

  final PlanCard plan;
  final PartySelection selection;

  /// Booking id (tables) or registration id (meetups).
  final String id;

  /// The server's quote: exactly what will be charged.
  final PriceQuote quote;
  final bool confirmed;
  final DateTime? expiresAt;
  final String? checkInCode;

  PlanSource get source => plan.source;
  bool get needsPayment => !confirmed && quote.total > 0;
}

/// Creates and releases seat holds for Explore plans, hiding which backend
/// inventory (supper tables or meetups) a plan lives in.
class PlanHoldRepository {
  const PlanHoldRepository();

  static const _timeout = Duration(seconds: 12);

  Future<PlanHold> hold(PlanCard plan, PartySelection s) async {
    final requestedAt = DateTime.now();
    return switch (plan.source) {
      PlanSource.table => _holdTable(plan, s, requestedAt),
      PlanSource.meetup => _holdMeetup(plan, s, requestedAt),
    };
  }

  /// Gives the seats back. Best effort: a hold the server can't find has
  /// already lapsed, which is the outcome we wanted anyway.
  Future<void> release(PlanHold h) async {
    if (h.confirmed) return;
    try {
      await switch (h.source) {
        PlanSource.table => bookingsApi.cancel(h.id),
        PlanSource.meetup => meetupsApi.cancel(h.id),
      }.timeout(_timeout);
    } catch (_) {}
  }

  Future<PlanHold> _holdTable(PlanCard plan, PartySelection s, DateTime requestedAt) async {
    final res = await bookingsApi
        .create(tableId: plan.id, bookingType: s.tableBookingType, seatsBooked: s.seats, lockRemaining: s.lockRemaining)
        .timeout(_timeout);
    final booking = _map(res['booking'], 'booking');
    return PlanHold(
      plan: plan,
      selection: s,
      id: booking['id'] as String,
      quote: _quote(res, plan, s),
      confirmed: booking['status'] == 'CONFIRMED',
      expiresAt: _deadline(res, requestedAt),
      checkInCode: booking['checkInCode'] as String?,
    );
  }

  Future<PlanHold> _holdMeetup(PlanCard plan, PartySelection s, DateTime requestedAt) async {
    final res = await meetupsApi.register(plan.id, seats: s.seats).timeout(_timeout);
    final reg = _map(res['registration'], 'registration');
    final status = reg['status'];
    return PlanHold(
      plan: plan,
      selection: s,
      id: reg['id'] as String,
      quote: _quote(res, plan, s),
      confirmed: status == 'CONFIRMED' || status == 'ATTENDED',
      expiresAt: _deadline(res, requestedAt),
      checkInCode: reg['checkInCode'] as String?,
    );
  }

  static PriceQuote _quote(Map<String, dynamic> res, PlanCard plan, PartySelection s) {
    final pricing = res['pricing'];
    if (pricing is Map<String, dynamic>) {
      return PriceQuote.fromJson(pricing, unitPrice: plan.price, seats: s.seats);
    }
    // Older servers: same formula, computed here.
    return PriceQuote.estimate(unitPrice: plan.price, seats: s.seats, party: plan.party, privateHold: s.lockRemaining);
  }

  /// Hold deadline, measured from when we asked (not when the reply arrived),
  /// so a slow network never shows the guest more time than they have.
  static DateTime? _deadline(Map<String, dynamic> res, DateTime requestedAt) {
    final ms = res['holdExpiresInMs'];
    return ms is num ? requestedAt.add(Duration(milliseconds: ms.round())) : null;
  }

  static Map<String, dynamic> _map(Object? v, String what) {
    if (v is Map<String, dynamic> && v['id'] is String) return v;
    throw FormatException('The server sent an incomplete $what.');
  }
}

const planHoldRepository = PlanHoldRepository();
