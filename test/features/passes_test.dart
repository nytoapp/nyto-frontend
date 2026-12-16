import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';

void main() {
  test('pass parses terms, refund and spots line', () {
    final p = Pass.fromJson({
      'id': 'b1',
      'source': 'table',
      'planId': 't1',
      'title': 'Supper Club',
      'category': 'dining',
      'startsAt': '2026-12-20T14:30:00Z',
      'status': 'CANCELLED',
      'code': '',
      'seats': 4,
      'lockedSeats': 2,
      'paid': 1718,
      'refund': {'amount': 859, 'done': true},
      'cancel': {'tier': 'HALF', 'refundPct': 50, 'refundAmount': 859, 'fullRefundUntil': '2026-12-19T14:30:00Z', 'cancelClosesAt': '2026-12-20T11:30:00Z'},
    });
    expect(p.status, PassStatus.cancelled);
    expect(p.code, isNull);
    expect(p.spotsLine, '4 spots · private group');
    expect(p.refundAmount, 859);
    expect(p.refundDone, isTrue);
    expect(p.cancel!.tier, CancelTier.half);
    expect(p.cancel!.allowed, isTrue);
  });

  test('locked terms and junk are safe', () {
    final p = Pass.fromJson({'cancel': {'tier': 'LOCKED'}, 'seats': 'x'});
    expect(p.cancel!.allowed, isFalse);
    expect(p.seats, 1);
    expect(Pass.fromJson({}).cancel, isNull);
  });

  test('stats keep reliability hidden until earned', () {
    final s = ProfileStats.fromJson({'outingsAttended': 1, 'streak': 1, 'reliabilityPct': null, 'reliabilityNeeds': 2});
    expect(s.reliabilityPct, isNull);
    expect(ProfileStats.fromJson({'reliabilityPct': 92}).reliabilityPct, 92);
  });

  test('my pass on a plan', () {
    expect(MyPass.fromJson(null), isNull);
    expect(MyPass.fromJson({'id': 'r1', 'code': 'AB12', 'seats': 2})!.seats, 2);
  });
  test('hosted plan phase reads LIVE and ENDED, defaults to upcoming', () {
    HostedPlan p(Object? phase) => HostedPlan.fromJson({'planId': 'h1', 'startsAt': '2026-12-16T14:30:00Z', 'phase': phase});
    expect(p('LIVE').phase, HostedPhase.live);
    expect(p('ENDED').phase, HostedPhase.ended);
    expect(p(null).phase, HostedPhase.upcoming);
  });
}
