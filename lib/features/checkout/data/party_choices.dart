import 'package:flutter/foundation.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// The choices on the "How many spots?" screen for one plan, derived from
/// the server's [PartyOptions]. Pure, so the rules are unit-tested.
@immutable
class PartyChoices {
  const PartyChoices(this.plan);

  final PlanCard plan;

  PartyOptions get _o => plan.party;

  static const squadMin = 3;

  /// Party modes offered, in display order. Empty when nothing is bookable.
  List<PartyMode> get modes => switch (_o.style) {
    PartyStyle.couple => [if (_o.maxSeats >= 2) PartyMode.couple],
    PartyStyle.solo => [if (_o.maxSeats >= 1) PartyMode.solo],
    PartyStyle.open => [
      if (_o.maxSeats >= 1) PartyMode.solo,
      if (_o.maxSeats >= 2) PartyMode.duo,
      if (_o.maxSeats >= squadMin) PartyMode.squad,
    ],
  };

  int get squadMax => _o.maxSeats;

  /// Starts on the first option; a squad starts at the size that earns the
  /// first offer when it fits, since that's what most groups end up picking.
  PartySelection? get initial {
    if (modes.isEmpty) return null;
    return select(modes.first);
  }

  PartySelection select(PartyMode mode, {int? seats}) {
    final n = switch (mode) {
      PartyMode.solo => 1,
      PartyMode.duo || PartyMode.couple => 2,
      PartyMode.squad => (seats ?? _defaultSquad).clamp(squadMin, squadMax),
    };
    return PartySelection(mode: mode, seats: n);
  }

  int get _defaultSquad {
    final firstOffer = _o.groupOffers.isEmpty ? null : _o.groupOffers.last.minSeats;
    return firstOffer != null && firstOffer <= squadMax ? firstOffer : squadMin;
  }

  /// Seats for [mode] at its default size, for its row's price.
  int seatsFor(PartyMode mode) => select(mode).seats;

  /// Whether [s] may close the rest of the table. Mirrors the server: an
  /// empty Weekly / Women-Led paid table, and seats left over to close.
  bool canLock(PartySelection s) => _o.canLockPrivately && s.mode == PartyMode.squad && s.seats < plan.spotsLeft;

  /// Seats that a lock would close for [s].
  int lockedSeatsFor(PartySelection s) => canLock(s) ? plan.spotsLeft - s.seats : 0;

  /// The next offer [seats] could reach by adding people, if one is in reach:
  /// `(more: 1, pct: 10)` reads "Add 1 more for 10% off".
  ({int more, int pct})? nextOffer(int seats) {
    for (final o in _o.groupOffers.reversed) {
      if (o.minSeats > seats && o.minSeats <= squadMax) return (more: o.minSeats - seats, pct: o.pct);
    }
    return null;
  }
}
