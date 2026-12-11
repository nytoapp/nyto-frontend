import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/activity/activity_sheet.dart';
import 'package:nyto_app/features/host/data/host_models.dart';

void main() {
  test('HostedPlanDetail totals come from the guest list', () {
    final d = HostedPlanDetail.fromJson({
      'plan': {'id': 'm1', 'title': 'Door test', 'startsAt': '2026-12-20T14:00:00Z', 'capacity': 6, 'minGuests': 3, 'venueName': 'Cafe', 'mode': 'SEATS'},
      'door': 'open',
      'guests': [
        {'registrationId': 'r1', 'firstName': 'Gita', 'seats': 2, 'checkedIn': true, 'verified': true},
        {'registrationId': 'r2', 'firstName': 'Om', 'seats': 1, 'checkedIn': false},
      ],
    });
    expect(d.row.sold, 3);
    expect(d.row.checkedIn, 2);
    expect(d.row.door, DoorState.open);
    expect(d.guests.last.checkedInCopy().checkedIn, isTrue);
  });

  test('HostOverview reads club and plan rows', () {
    final o = HostOverview.fromJson({
      'tier': 'organizer',
      'club': {'id': 'c', 'slug': 'run', 'name': 'Run Club', 'followers': 40},
      'upcoming': [
        {'id': 'm1', 'title': 'A', 'startsAt': '2026-12-20T14:00:00Z', 'capacity': 20, 'sold': 12, 'door': 'notYet'},
      ],
      'recent': [],
    });
    expect(o.tier, HostTier.organizer);
    expect(o.club?.followers, 40);
    expect(o.upcoming.single.sold, 12);
    expect(o.isEmpty, isFalse);
  });

  test('ActivityItem falls back safely on an unknown kind', () {
    final a = ActivityItem.fromJson({'id': 'x', 'kind': 'mystery', 'title': 'T', 'body': 'B', 'at': '2026-12-12T10:00:00Z', 'target': {'type': 'requests'}});
    expect(a.kind, ActivityKind.chat);
    expect(a.target['type'], 'requests');
  });
}
