import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';

Map<String, dynamic> _card([Map<String, dynamic> over = const {}]) => {
      'id': 'm1',
      'source': 'meetup',
      'category': 'sports',
      'hostType': 'VENUE',
      'audience': 'OPEN',
      'title': 'Watch Party',
      'subtitle': 'Front-screen sofas',
      'startsAt': '2026-12-10T15:00:00.000Z',
      'bookingOpensAt': null,
      'city': 'Hyderabad',
      'area': 'Gachibowli',
      'venueName': 'SkyDeck',
      'location': {'lat': 17.44, 'lng': 78.35},
      'coverImageUrl': null,
      'price': 350,
      'priceUnit': 'seat',
      'paymentNote': 'Cover + 1 drink',
      'capacity': 8,
      'taken': 5,
      'minGuests': 4,
      'guestInitials': ['R', 'A'],
      'community': {'id': 'g1', 'name': 'SkyDeck Sports Collective'},
      ...over,
    };

void main() {
  group('PlanCard.fromJson', () {
    test('parses every field', () {
      final p = PlanCard.fromJson(_card());
      expect(p.source, PlanSource.meetup);
      expect(p.category, DsCategory.sports);
      expect(p.hostType, PlanHostType.venue);
      expect(p.spotsLeft, 3);
      expect(p.crowdConfirmed, isTrue);
      expect(p.location?.lat, 17.44);
      expect(p.place, 'Gachibowli, Hyderabad');
      expect(p.badge, 'Venue · SkyDeck Sports Collective');
      expect(p.photo, 'asset://explore/sports_stadium.jpg');
    });

    test('never throws on missing or malformed fields', () {
      final p = PlanCard.fromJson({'id': 'x', 'price': 'oops', 'location': 'nowhere', 'guestInitials': [1, 'K']});
      expect(p.price, 0);
      expect(p.isFree, isTrue);
      expect(p.location, isNull);
      expect(p.guestInitials, ['K']);
      expect(p.category, DsCategory.dining);
    });

    test('women-led NYTO Original badge', () {
      final p = PlanCard.fromJson(_card({'hostType': 'NYTO_ORIGINAL', 'audience': 'WOMEN_LED', 'community': null}));
      expect(p.badge, '★ NYTO Original · Women-led');
    });
  });

  test('ExploreFeed drops cards without an id', () {
    final feed = ExploreFeed.fromJson({
      'instant': [_card(), {'title': 'no id'}],
      'open': const [],
      'comingSoon': 'bad',
    });
    expect(feed.instant, hasLength(1));
    expect(feed.comingSoon, isEmpty);
  });

  group('ExploreFilters', () {
    test('only sends set filters', () {
      expect(const ExploreFilters().toQuery(), isEmpty);
      final f = const ExploreFilters(category: DsCategory.music)
          .copyWith(day: () => DayFilter.weekend, price: () => PriceFilter.mid, audience: () => PlanAudience.womenLed);
      expect(f.toQuery(), {'category': 'music', 'day': 'weekend', 'price': '500to1000', 'audience': 'WOMEN_LED'});
    });

    test('copyWith can clear a value and clearSecondary keeps category', () {
      final f = const ExploreFilters(category: DsCategory.games, day: DayFilter.today);
      expect(f.copyWith(day: () => null).day, isNull);
      expect(f.clearSecondary(), const ExploreFilters(category: DsCategory.games));
      expect(f.hasSecondary, isTrue);
    });
  });

  group('ExploreFormat', () {
    test('when / time', () {
      final d = DateTime(2026, 12, 10, 20, 0);
      expect(ExploreFormat.when(d), 'Thu, 10 Dec · 8:00\u00A0PM');
      expect(ExploreFormat.time(DateTime(2026, 1, 1, 0, 5)), '12:05\u00A0AM');
      expect(ExploreFormat.time(DateTime(2026, 1, 1, 12, 30)), '12:30\u00A0PM');
    });

    test('opensIn', () {
      final now = DateTime(2026, 12, 10, 12);
      expect(ExploreFormat.opensIn(now.subtract(const Duration(minutes: 5)), now), 'Open now');
      expect(ExploreFormat.opensIn(now.add(const Duration(minutes: 25)), now), 'Opens in 25 min');
      expect(ExploreFormat.opensIn(now.add(const Duration(hours: 10)), now), 'Opens in 10h');
      expect(ExploreFormat.opensIn(now.add(const Duration(days: 3)), now), 'Opens in 3d');
    });

    test('spotsLeft pluralises seats and passes', () {
      expect(ExploreFormat.spotsLeft(PlanCard.fromJson(_card({'taken': 7}))), '1 spot left');
      expect(ExploreFormat.spotsLeft(PlanCard.fromJson(_card({'priceUnit': 'pass', 'capacity': 24, 'taken': 18}))), '6 passes left');
    });
  });

  test('TravelEstimate is sane for a Hyderabad cross-town trip', () {
    // Jubilee Hills → Gachibowli is roughly 7 km as the crow flies.
    final km = TravelEstimate.distanceKm(17.4239, 78.4070, 17.4401, 78.3489);
    expect(km, inInclusiveRange(6, 8));
    expect(TravelEstimate.cabMinutes(km), inInclusiveRange(25, 35));
    expect(TravelEstimate.walkMinutes(km), greaterThan(100));
  });

  group('PlanCard.whereLine', () {
    PlanCard card({String venue = '', String? area}) => PlanCard.fromJson({
          'id': 'p',
          'source': 'meetup',
          'title': 'T',
          'startsAt': '2026-12-20T14:00:00Z',
          'venueName': venue,
          if (area != null) 'area': area,
          'city': 'Hyderabad',
        });

    test('joins venue and place', () {
      expect(card(venue: 'Olive', area: 'Jubilee Hills').whereLine(), 'Olive · Jubilee Hills, Hyderabad');
    });

    test('never starts with a separator when the venue is missing', () {
      expect(card().whereLine(), 'Hyderabad');
      expect(card().whereLine(', '), 'Hyderabad');
    });
  });
  group('ExploreFeed discovery', () {
    test('reads featured and forYou, tolerating bad shapes', () {
      final feed = ExploreFeed.fromJson({
        'instant': [],
        'open': [],
        'comingSoon': [],
        'featured': _card({'id': 'f1'}),
        'forYou': [_card({'id': 'y1'}), 'junk', _card({'id': ''})],
      });
      expect(feed.featured?.id, 'f1');
      expect(feed.forYou.map((p) => p.id), ['y1']);
      expect(feed.isEmpty, isFalse);
    });

    test('older servers without the new keys still parse', () {
      final feed = ExploreFeed.fromJson({'instant': [], 'open': [], 'comingSoon': [], 'featured': 'nope'});
      expect(feed.featured, isNull);
      expect(feed.forYou, isEmpty);
      expect(feed.isEmpty, isTrue);
    });
  });

  group('ExploreFilters search', () {
    test('sends q only when searching and counts in equality', () {
      const plain = ExploreFilters();
      final searched = plain.copyWith(query: 'chai');
      expect(plain.toQuery().containsKey('q'), isFalse);
      expect(searched.toQuery()['q'], 'chai');
      expect(searched.isSearching, isTrue);
      expect(searched == plain, isFalse);
      expect(searched.clearSecondary().query, 'chai');
    });
  });
}
