import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/host/data/host_models.dart';

void main() {
  group('HostProfile', () {
    test('reads organizer limits from the server', () {
      final p = HostProfile.fromJson({
        'tier': 'organizer',
        'club': {'name': 'Run Club'},
        'liveCount': 2,
        'limits': {'minSpots': 15, 'maxSpots': 150, 'maxPrice': 10000, 'maxLivePlans': 20, 'poster': true},
        'minLeadMinutes': 120,
        'maxLeadDays': 30,
        'areas': ['Kondapur', 'Madhapur'],
      });
      expect(p.tier, HostTier.organizer);
      expect(p.clubName, 'Run Club');
      expect(p.maxSpots, 150);
      expect(p.poster, isTrue);
      expect(p.atLimit, isFalse);
      expect(p.areas, hasLength(2));
    });

    test('falls back to member limits on a thin response', () {
      final p = HostProfile.fromJson({'liveCount': 3});
      expect(p.tier, HostTier.member);
      expect(p.maxSpots, 8);
      expect(p.atLimit, isTrue);
    });
  });

  test('a Find Company draft always sends price 0', () {
    final json = HostPlanDraft(
      category: 'movies',
      mode: PlanMode.findCompany,
      title: '  Late show  ',
      description: '   ',
      area: 'Kondapur',
      venueName: 'PVR',
      startsAt: DateTime.utc(2026, 12, 20, 15),
      spots: 4,
      price: 500,
      coverImageUrl: null,
    ).toJson();
    expect(json['price'], 0);
    expect(json['mode'], 'FIND_COMPANY');
    expect(json['title'], 'Late show');
    expect(json.containsKey('description'), isFalse);
    expect(json.containsKey('coverImageUrl'), isFalse);
    expect(json['startsAt'], '2026-12-20T15:00:00.000Z');
  });

  test('ClubProfile parses stats, news and the next plan', () {
    final c = ClubProfile.fromJson({
      'id': 'c1',
      'slug': 'run',
      'name': 'Run Club',
      'verified': true,
      'following': true,
      'interests': ['sports'],
      'stats': {'followers': 12, 'outingsHosted': 4, 'showUpPct': null},
      'gallery': ['https://a', 'https://b'],
      'latestUpdate': {'body': 'New route!', 'at': '2026-12-10T10:00:00Z'},
      'nextPlan': {'id': 'm1', 'title': '5k loop', 'startsAt': '2026-12-14T01:00:00Z', 'venueName': 'KBR Park', 'price': 0},
    });
    expect(c.summary.followers, 12);
    expect(c.summary.following, isTrue);
    expect(c.summary.category, 'sports');
    expect(c.stats.showUpPct, isNull);
    expect(c.gallery, hasLength(2));
    expect(c.latestUpdate, 'New route!');
    expect(c.nextPlan?.title, '5k loop');
  });

  test('member-hosted cards show who hosts and Find Company', () {
    final card = PlanCard.fromJson({
      'id': 'm1',
      'source': 'meetup',
      'category': 'movies',
      'hostType': 'MEMBER',
      'audience': 'OPEN',
      'title': 'Late show',
      'startsAt': '2026-12-20T15:00:00Z',
      'city': 'Hyderabad',
      'venueName': 'PVR',
      'price': 0,
      'capacity': 4,
      'taken': 0,
      'mode': 'FIND_COMPANY',
      'hostName': 'Meera',
    });
    expect(card.findCompany, isTrue);
    expect(card.badge, 'Hosted by Meera');
  });
}
