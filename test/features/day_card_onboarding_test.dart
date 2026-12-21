import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/onboarding/day_card_onboarding.dart';
import 'package:nyto_app/features/onboarding/interest_catalog.dart';

PlanCard _plan(String id, DsCategory category, DateTime startsAt) => PlanCard.fromJson({
  'id': id,
  'source': 'meetup',
  'category': category.apiId,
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
  // Monday 21 Dec 2026; Saturday is the 26th.
  final brunch = _plan('brunch', DsCategory.dining, DateTime(2026, 12, 26, 10));
  final run = _plan('run', DsCategory.sports, DateTime(2026, 12, 22, 7));
  final dinner = _plan('dinner', DsCategory.dining, DateTime(2026, 12, 23, 20));
  final quiz = _plan('quiz', DsCategory.games, DateTime(2026, 12, 23, 14));
  final plans = [dinner, quiz, brunch, run, dinner];

  group('free times', () {
    test('cover the whole day, not only evenings', () {
      expect(FreeTime.morning.fits(DateTime(2026, 12, 22, 7)), isTrue);
      expect(FreeTime.afternoon.fits(DateTime(2026, 12, 22, 14)), isTrue);
      expect(FreeTime.evening.fits(DateTime(2026, 12, 22, 20)), isTrue);
      expect(FreeTime.weekend.fits(DateTime(2026, 12, 26, 10)), isTrue);
      expect(FreeTime.weekend.fits(DateTime(2026, 12, 22, 10)), isFalse);
      for (final t in FreeTime.values) {
        expect('${t.label} ${t.hint}'.toLowerCase(), isNot(contains('night')));
      }
    });

    test('ids match the server', () {
      expect(FreeTime.values.map((t) => t.name), ['morning', 'afternoon', 'evening', 'weekend']);
    });
  });

  group('matches', () {
    test('no answers yet: every plan, once, soonest first', () {
      expect(const DayAnswers().matches(plans).map((p) => p.id), ['run', 'quiz', 'dinner', 'brunch']);
    });

    test('a vibe narrows to its kind of plan', () {
      expect(const DayAnswers(vibes: {DsCategory.dining}).matches(plans).map((p) => p.id), ['dinner', 'brunch']);
    });

    test('vibe and time combine', () {
      final a = const DayAnswers(vibes: {DsCategory.dining}, times: {FreeTime.weekend});
      expect(a.matches(plans).map((p) => p.id), ['brunch']);
    });

    test('any picked time is enough', () {
      final a = const DayAnswers(times: {FreeTime.morning, FreeTime.afternoon});
      expect(a.matches(plans).map((p) => p.id), ['run', 'quiz', 'brunch']);
    });
  });

  group('readiness', () {
    final today = DateTime(2026, 12, 21);

    test('needs a name and an 18+ birthday', () {
      expect(const DayAnswers().missing(today), 'Add your name and birthday');
      expect(DayAnswers(birthday: DateTime(1998, 3, 12)).missing(today), 'Add your first name');
      expect(const DayAnswers(name: 'Ira').missing(today), 'Add your birthday');
      expect(DayAnswers(name: 'Ira', birthday: DateTime(2010, 1, 1)).missing(today), 'NYTO is for people 18 and over');
      expect(DayAnswers(name: 'Ira', birthday: DateTime(1998, 3, 12)).ready(today), isTrue);
    });

    test('age turns on the birthday itself', () {
      expect(DayAnswers.ageOn(DateTime(2008, 12, 21), today), 18);
      expect(DayAnswers.ageOn(DateTime(2008, 12, 22), today), 17);
    });
  });

  test('every tile saves interests the catalogue knows', () {
    final known = {for (final g in interestCatalog) ...g.items.map((i) => i.id)};
    for (final t in VibeTile.all) {
      for (final id in t.interests) {
        expect(known, contains(id), reason: '${t.label} → $id');
      }
    }
    expect(VibeTile.fromInterests(['brunch', 'chess']), {DsCategory.dining});
  });
}
