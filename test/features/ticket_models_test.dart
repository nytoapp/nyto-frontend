import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/host/data/host_models.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';

void main() {
  test('a guest knows whether the host has sent their ticket', () {
    final g = HostGuest.fromJson({'registrationId': 'r1', 'firstName': 'Ravi', 'seats': 1, 'ticketSent': true});
    expect(g.ticketSent, isTrue);
    expect(HostGuest.fromJson({'registrationId': 'r2'}).ticketSent, isFalse);
    // Checking in keeps the ticket flag.
    expect(g.checkedInCopy().ticketSent, isTrue);
  });

  test('a pass shows the ticket only when one was sent', () {
    Map<String, dynamic> pass(bool? sent) => {
      'id': 'p1',
      'source': 'meetup',
      'planId': 'm1',
      'title': 'Dune at PVR',
      'startsAt': DateTime(2027).toIso8601String(),
      'status': 'CONFIRMED',
      'ticketSent': ?sent,
    };
    expect(Pass.fromJson(pass(true)).ticketSent, isTrue);
    expect(Pass.fromJson(pass(null)).ticketSent, isFalse);
  });
}
