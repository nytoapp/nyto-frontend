import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/passes/data/passes_models.dart';
import 'package:nyto_app/features/profile/plan_passport.dart';

void main() {
  final json = {
    'stamps': [
      {'id': 'b', 'title': 'Badminton doubles', 'category': 'sports', 'startsAt': '2026-12-20T13:00:00.000Z', 'area': 'Gachibowli'},
      {'id': 'a', 'title': 'Supper', 'category': 'dining', 'startsAt': '2026-12-10T14:30:00.000Z'},
      {'title': 'no id, dropped'},
    ],
    'areas': ['Gachibowli', ''],
    'categories': [],
    'peopleMet': 7,
    'metInitials': ['R', 'Ananya'],
  };

  test('reads stamps, places and people met; keeps initials to one letter', () {
    final p = PlanPassport.fromJson(json);
    expect(p.stamps.map((s) => s.id), ['b', 'a']);
    expect(p.stamps.first.area, 'Gachibowli');
    expect(p.areas, ['Gachibowli']);
    expect(p.peopleMet, 7);
    expect(p.metInitials, ['R', 'A']);
  });

  Widget host(PlanPassport? p) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: PlanPassportCard(
          name: 'Meera',
          passport: p,
          stats: const ProfileStats(outingsAttended: 2, streak: 2, reliabilityPct: null, reliabilityNeeds: 1),
        ),
      ),
    ),
  );

  testWidgets('shows a stamp per plan with its date and place', (tester) async {
    await tester.pumpWidget(host(PlanPassport.fromJson(json)));
    await tester.pumpAndSettle();
    expect(find.text('Meera'), findsOneWidget);
    expect(find.text('People met'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('GACHIBOWLI'), findsOneWidget);
    expect(find.text('HYDERABAD'), findsOneWidget, reason: 'a stamp without an area falls back to the city');
  });

  testWidgets('a new member sees how to earn the first stamp', (tester) async {
    await tester.pumpWidget(host(PlanPassport.empty));
    await tester.pumpAndSettle();
    expect(find.text('Your first stamp is one plan away'), findsOneWidget);
  });
}
