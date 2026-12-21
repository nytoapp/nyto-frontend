import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/widgets/day_timeline.dart';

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
  final now = DateTime(2026, 12, 21, 10, 20);

  test('pins today\'s plans from the current hour, once each, in start order', () {
    final a = _plan('a', DateTime(2026, 12, 21, 18));
    final b = _plan('b', DateTime(2026, 12, 21, 12));
    final past = _plan('past', DateTime(2026, 12, 21, 8));
    final tomorrow = _plan('t', DateTime(2026, 12, 22, 9));
    final l = TimelineLayout.build([a, b, a, past, tomorrow], now);
    expect(l.dayLabel, 'Today');
    expect(l.slots.map((s) => s.plan.id), ['b', 'a']);
    expect(l.start, DateTime(2026, 12, 21, 10));
    expect(l.slots.first.x, 2 * TimelineLayout.hourWidth);
  });

  test('a plan that just started stays on as live', () {
    final l = TimelineLayout.build([_plan('live', DateTime(2026, 12, 21, 9, 50))], now);
    expect(l.slots.single.plan.id, 'live');
    expect(l.start, DateTime(2026, 12, 21, 9));
  });

  test('plans close together take separate lanes and never overlap', () {
    final plans = [for (var i = 0; i < 5; i++) _plan('p$i', DateTime(2026, 12, 21, 12, i * 10))];
    final l = TimelineLayout.build(plans, now);
    expect(l.lanes, TimelineLayout.maxLanes);
    for (final a in l.slots) {
      for (final b in l.slots) {
        if (identical(a, b) || a.lane != b.lane) continue;
        expect((a.x - b.x).abs() >= TimelineLayout.cardWidth, isTrue, reason: '${a.plan.id} vs ${b.plan.id}');
      }
    }
  });

  test('from 10 pm the strip shows tomorrow', () {
    final late = DateTime(2026, 12, 21, 22, 30);
    final l = TimelineLayout.build([_plan('m', DateTime(2026, 12, 22, 8))], late);
    expect(l.dayLabel, 'Tomorrow');
    expect(l.slots.single.plan.id, 'm');
  });

  test('countdowns read naturally', () {
    expect(startsIn(DateTime(2026, 12, 21, 11), now), 'in 40 min');
    expect(startsIn(DateTime(2026, 12, 21, 12, 30), now), 'in 2 h 10 min');
    expect(startsIn(DateTime(2026, 12, 21, 10), now), 'Live now');
    expect(startsIn(DateTime(2026, 12, 21, 19, 5), now), '7:05 pm');
  });

  test('with nothing left today, it looks ahead to tomorrow', () {
    final evening = DateTime(2026, 12, 21, 21, 40);
    final l = TimelineLayout.build([_plan('run', DateTime(2026, 12, 22, 6, 30))], evening);
    expect(l.dayLabel, 'Tomorrow');
    expect(l.start, DateTime(2026, 12, 22, 6));
  });
}
