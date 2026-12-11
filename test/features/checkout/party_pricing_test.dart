import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/checkout/data/party_choices.dart';
import 'package:nyto_app/features/checkout/data/plan_hold.dart';
import 'package:nyto_app/features/checkout/data/price_quote.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

Map<String, dynamic> _party({
  String style = 'open',
  int maxSeats = 6,
  bool canLock = false,
}) =>
    {
      'style': style,
      'maxSeats': maxSeats,
      'canLockPrivately': canLock,
      'privateHoldFee': 200,
      'groupOffers': [
        {'minSeats': 4, 'pct': 10},
        {'minSeats': 6, 'pct': 15},
      ],
    };

PlanCard _plan({int price = 1000, int capacity = 6, int taken = 0, Map<String, dynamic>? party}) => PlanCard.fromJson({
      'id': 't1',
      'source': 'table',
      'title': 'Long Table',
      'startsAt': '2026-12-12T14:00:00Z',
      'price': price,
      'capacity': capacity,
      'taken': taken,
      'party': party ?? _party(),
    });

void main() {
  group('PriceQuote.estimate mirrors the server (pricing.test.ts)', () {
    final party = PartyOptions.fromJson(_party());

    test('solo seat: GST, no offer', () {
      final q = PriceQuote.estimate(unitPrice: 1199, seats: 1, party: party);
      expect((q.subtotal, q.discount, q.gst, q.total), (1199, 0, 60, 1259));
    });

    test('squad of 4: 10% before GST', () {
      final q = PriceQuote.estimate(unitPrice: 1000, seats: 4, party: party);
      expect((q.discountPct, q.discount, q.gst, q.total), (10, 400, 180, 3780));
    });

    test('full crew of 6: 15%', () {
      final q = PriceQuote.estimate(unitPrice: 1000, seats: 6, party: party);
      expect((q.discount, q.gst, q.total), (900, 255, 5355));
    });

    test('private hold fee is taxed', () {
      final q = PriceQuote.estimate(unitPrice: 1000, seats: 4, party: party, privateHold: true);
      expect((q.holdFee, q.gst, q.total), (200, 190, 3990));
    });

    test('free plans cost nothing', () {
      expect(PriceQuote.estimate(unitPrice: 0, seats: 3, party: party, privateHold: true).total, 0);
    });

    test('rounds halves up, like Math.round', () {
      // 5% of 1190 = 59.5 → 60
      expect(PriceQuote.estimate(unitPrice: 1190, seats: 1, party: party).gst, 60);
    });
  });

  group('PriceQuote.fromJson', () {
    test('reads the server quote', () {
      final q = PriceQuote.fromJson(
        {'subtotal': 4000, 'discountPct': 10, 'discount': 400, 'holdFee': 200, 'gst': 190, 'total': 3990},
        unitPrice: 1000,
        seats: 4,
      );
      expect((q.afterOffer, q.holdFee, q.total), (3600, 200, 3990));
    });

    test('accepts the legacy {seatSubtotal, gst, total} shape', () {
      final q = PriceQuote.fromJson({'seatSubtotal': 2000, 'gst': 100, 'total': 2100}, unitPrice: 1000, seats: 2);
      expect((q.subtotal, q.discount, q.total), (2000, 0, 2100));
    });
  });

  group('PartyOptions.fromJson', () {
    test('missing options fall back to solo only', () {
      expect(PartyOptions.fromJson(null).style, PartyStyle.solo);
      expect(PartyOptions.fromJson('junk').maxSeats, 1);
    });

    test('sorts offers largest first and skips malformed ones', () {
      final o = PartyOptions.fromJson({
        ..._party(),
        'groupOffers': [
          {'minSeats': 4, 'pct': 10},
          {'minSeats': 'x'},
          {'minSeats': 6, 'pct': 15},
        ],
      });
      expect(o.groupOffers.map((g) => g.minSeats), [6, 4]);
      expect([o.offerPctFor(3), o.offerPctFor(4), o.offerPctFor(7)], [0, 10, 15]);
    });
  });

  group('PartyChoices', () {
    test('open plans offer solo, duo and squad', () {
      expect(PartyChoices(_plan()).modes, [PartyMode.solo, PartyMode.duo, PartyMode.squad]);
    });

    test('squad is hidden when fewer than 3 spots are left', () {
      expect(PartyChoices(_plan(party: _party(maxSeats: 2))).modes, [PartyMode.solo, PartyMode.duo]);
    });

    test('couples tables offer one couple, or nothing when full', () {
      expect(PartyChoices(_plan(party: _party(style: 'couple', maxSeats: 2))).modes, [PartyMode.couple]);
      expect(PartyChoices(_plan(party: _party(style: 'couple', maxSeats: 0))).modes, isEmpty);
    });

    test('a squad starts at the first offer size and stays in range', () {
      final c = PartyChoices(_plan());
      expect(c.select(PartyMode.squad).seats, 4);
      expect(c.select(PartyMode.squad, seats: 99).seats, 6);
      expect(c.select(PartyMode.squad, seats: 1).seats, 3);
    });

    test('nudges toward the next offer within reach', () {
      final c = PartyChoices(_plan());
      expect(c.nextOffer(3), (more: 1, pct: 10));
      expect(c.nextOffer(4), (more: 2, pct: 15));
      expect(c.nextOffer(6), isNull);
      expect(PartyChoices(_plan(party: _party(maxSeats: 5))).nextOffer(4), isNull);
    });

    test('lock is offered only when the server allows it and seats remain', () {
      final c = PartyChoices(_plan(party: _party(canLock: true)));
      const four = PartySelection(mode: PartyMode.squad, seats: 4);
      expect(c.canLock(four), isTrue);
      expect(c.lockedSeatsFor(four), 2);
      expect(c.canLock(const PartySelection(mode: PartyMode.squad, seats: 6)), isFalse);
      expect(c.canLock(const PartySelection(mode: PartyMode.duo, seats: 2)), isFalse);
      expect(PartyChoices(_plan()).canLock(four), isFalse);
    });

    test('maps selections to the table booking type the server expects', () {
      expect(const PartySelection(mode: PartyMode.solo, seats: 1).tableBookingType, 'SOLO');
      expect(const PartySelection(mode: PartyMode.couple, seats: 2).tableBookingType, 'COUPLE');
      expect(const PartySelection(mode: PartyMode.squad, seats: 5).tableBookingType, 'GROUP');
    });
  });
}
