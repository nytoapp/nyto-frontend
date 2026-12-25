import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';

void main() {
  RosterMember member(Map<String, dynamic> extra) => RosterMember.fromJson({'id': 'u1', 'firstName': 'Ravi', ...extra});

  test('says where a member comes from and how far, never more', () {
    expect(member({'from': 'Madhapur', 'kmAway': 3}).fromLine, 'From Madhapur · 3 km away');
    expect(member({'from': 'Madhapur', 'kmAway': 0}).fromLine, 'From Madhapur · same area');
    expect(member({'from': 'Madhapur'}).fromLine, 'From Madhapur');
    expect(member({}).fromLine, isNull);
  });

  test('keeps the area when a hello changes state', () {
    final m = member({'from': 'Kondapur', 'kmAway': 5}).withHi(HiState.sent);
    expect(m.fromLine, 'From Kondapur · 5 km away');
  });
}
