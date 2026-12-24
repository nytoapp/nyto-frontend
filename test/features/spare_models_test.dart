import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';

Map<String, dynamic> _json({Object? price = 250, double? km = 1.24, String status = 'OPEN'}) => {
  'id': 's1',
  'kind': 'MOVIE',
  'title': 'Pushpa 3',
  'venueName': 'PVR Inorbit',
  'area': 'Madhapur',
  'lat': 17.43,
  'lng': 78.38,
  'startsAt': '2026-12-25T13:30:00.000Z',
  'spots': 2,
  'spotsLeft': 1,
  'pricePerSpot': price,
  'faceValue': 250,
  'seats': null,
  'status': status,
  'poster': {'firstName': 'Sai', 'verified': true},
  'distanceKm': km,
  'hasTicket': true,
  'ticketUnlocksAt': '2026-12-25T12:30:00.000Z',
  'ticketReady': false,
  'isPoster': false,
  'claimedCount': 0,
  'claimers': <Object>[],
};

void main() {
  test('reads a spare and labels price and distance', () {
    final s = Spare.fromJson(_json());
    expect(s.kind, SpareKind.movie);
    expect(s.place, 'PVR Inorbit · Madhapur');
    expect(s.priceLabel, '₹250 each');
    expect(s.distanceLabel, '1.2 km');
    expect(s.canClaim, isTrue);
    expect(s.posterVerified, isTrue);
  });

  test('free, split the bill, metres and far distances', () {
    expect(Spare.fromJson(_json(price: 0)).priceLabel, 'Free');
    expect(Spare.fromJson(_json(price: null)).priceLabel, 'Split the bill');
    expect(Spare.fromJson(_json(km: 0.43)).distanceLabel, '450 m');
    expect(Spare.fromJson(_json(km: 14.6)).distanceLabel, '15 km');
    expect(Spare.fromJson(_json(km: null)).distanceLabel, isNull);
    // Out of town: a distance would only be noise.
    expect(Spare.fromJson(_json(km: 502)).distanceLabel, isNull);
    expect(Spare.fromJson(_json(km: 502)).nearbyKmValue, isNull);
  });

  test('a full post cannot be claimed and keeps its distance through withDistance', () {
    final s = Spare.fromJson(_json(status: 'FULL'));
    expect(s.canClaim, isFalse);
    expect(s.withDistance(3.5).distanceKm, 3.5);
  });

  test('a draft sends movie fields only for movies', () {
    final d = SpareDraft(
      kind: SpareKind.sports,
      title: 'Box cricket',
      venueName: 'Arena',
      startsAt: DateTime.utc(2026, 12, 25),
      spots: 2,
      pricePerSpot: 0,
      seats: 'X1',
    );
    final j = d.toJson();
    expect(j['kind'], 'SPORTS');
    expect(j.containsKey('seats'), isFalse);
    expect(j['pricePerSpot'], 0);
  });
}
