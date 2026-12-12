import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/checkout/data/cancel_promise.dart';

void main() {
  final now = DateTime(2026, 12, 12, 12);
  String at(Duration d, {bool free = false}) => cancelPromise(startsAt: now.add(d), isFree: free, now: now);

  test('more than 24h before promises a full refund', () {
    expect(at(const Duration(hours: 30)), contains('Full refund'));
  });
  test('3–24h before promises 50%', () {
    expect(at(const Duration(hours: 17)), contains('50%'));
    expect(at(const Duration(hours: 24)), contains('50%'));
  });
  test('under 3h cannot be cancelled, paid or free', () {
    expect(at(const Duration(hours: 2)), contains('can’t be cancelled'));
    expect(at(const Duration(hours: 2), free: true), contains('can’t be cancelled'));
  });
  test('free plans never mention refunds', () {
    expect(at(const Duration(hours: 30), free: true), isNot(contains('refund')));
  });
}
