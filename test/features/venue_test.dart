import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

void main() {
  test('dietary parses known values and ignores the rest', () {
    expect(PlanDietary.parse('VEGETARIAN'), PlanDietary.veg);
    expect(PlanDietary.parse('NON_VEGETARIAN'), PlanDietary.nonVeg);
    expect(PlanDietary.parse('nope'), isNull);
    expect(PlanDietary.parse(null), isNull);
  });

  test('plan card carries its venue and dietary', () {
    final card = PlanCard.fromJson({
      'id': 't1',
      'source': 'table',
      'title': 'Women-led table',
      'startsAt': '2026-12-26T14:00:00Z',
      'venue': {'id': 'v1', 'name': 'The Glasshouse Kitchen', 'area': 'Banjara Hills'},
      'dietary': 'VEGETARIAN',
    });
    expect(card.venue?.name, 'The Glasshouse Kitchen');
    expect(card.venue?.area, 'Banjara Hills');
    expect(card.dietary, PlanDietary.veg);
  });

  test('venue page parses menus and upcoming plans defensively', () {
    final page = VenuePage.fromJson({
      'id': 'v1',
      'name': 'The Glasshouse Kitchen',
      'area': 'Banjara Hills',
      'city': 'Hyderabad',
      'address': 'Road No. 12',
      'location': {'lat': 17.41, 'lng': 78.43},
      'hostedBy': 'NYTO',
      'menus': [
        {'name': 'Seasonal', 'dietary': 'VEGETARIAN', 'courses': ['Rasam', 'Biryani'], 'costPerHead': 1099},
        {'name': 'Empty', 'courses': []},
        'junk',
      ],
      'upcoming': [
        {'id': 't1', 'source': 'table', 'title': 'Table', 'startsAt': '2026-12-26T14:00:00Z'},
      ],
      'pastCount': 3,
    });
    expect(page.place, 'Banjara Hills, Hyderabad');
    expect(page.curated, isTrue);
    expect(page.menus.single.courses, ['Rasam', 'Biryani']);
    expect(page.menus.single.dietary, PlanDietary.veg);
    expect(page.upcoming.single.id, 't1');
    expect(page.pastCount, 3);
  });
}
