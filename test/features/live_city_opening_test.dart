import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/splash/live_city_opening.dart';

PlanCard _plan(String id, DateTime startsAt) => PlanCard.fromJson({
  'id': id,
  'source': 'meetup',
  'title': 'Plan $id',
  'startsAt': startsAt.toUtc().toIso8601String(),
  'city': 'Hyderabad',
  'venueName': 'Cafe',
  'price': 0,
  'capacity': 6,
  'taken': 1,
  'minGuests': 2,
});

void main() {
  group('DayPart', () {
    test('follows the clock through the whole day', () {
      expect(DayPart.of(DateTime(2026, 12, 21, 3)), DayPart.morning);
      expect(DayPart.of(DateTime(2026, 12, 21, 9)), DayPart.morning);
      expect(DayPart.of(DateTime(2026, 12, 21, 13)), DayPart.afternoon);
      expect(DayPart.of(DateTime(2026, 12, 21, 19)), DayPart.evening);
      expect(DayPart.of(DateTime(2026, 12, 21, 23)), DayPart.late);
    });

    test('never talks about the night', () {
      for (final p in DayPart.values) {
        expect('${p.eyebrow} ${p.mood}'.toLowerCase(), isNot(contains('night')));
      }
    });
  });

  group('CityPulse', () {
    final now = DateTime(2026, 12, 21, 10);

    test('counts today, once per plan, across every feed lane', () {
      final a = _plan('a', DateTime(2026, 12, 21, 18));
      final b = _plan('b', DateTime(2026, 12, 21, 12));
      final later = _plan('c', DateTime(2026, 12, 24, 12));
      final feed = ExploreFeed(instant: [a, b], open: [a, later], comingSoon: const []);
      final pulse = CityPulse.from(feed, now);
      expect(pulse.count, 2);
      expect(pulse.scope, 'today');
      expect(pulse.plans.map((p) => p.id), ['b', 'a']);
    });

    test('falls back to this week when today is empty', () {
      final feed = ExploreFeed(instant: [_plan('c', DateTime(2026, 12, 24, 12))], open: const [], comingSoon: const []);
      final pulse = CityPulse.from(feed, now);
      expect(pulse.count, 1);
      expect(pulse.scope, 'this week');
    });

    test('late at night it counts tomorrow', () {
      final late = DateTime(2026, 12, 21, 23);
      final feed = ExploreFeed(instant: [_plan('t', DateTime(2026, 12, 22, 11))], open: const [], comingSoon: const []);
      expect(CityPulse.from(feed, late).scope, 'tomorrow');
    });
  });
}
