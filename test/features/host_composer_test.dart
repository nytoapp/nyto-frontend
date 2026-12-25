import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/features/host/data/host_models.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';

class _FakeRepo extends HostRepository {
  _FakeRepo() : super(ApiClient());

  @override
  Future<HostProfile> profile() async => HostProfile.fromJson({
    'tier': 'member',
    'liveCount': 0,
    'limits': {'minSpots': 2, 'maxSpots': 8, 'maxPrice': 2000, 'maxLivePlans': 3, 'poster': false},
    'minLeadMinutes': 120,
    'maxLeadDays': 30,
    'areas': ['Madhapur', 'Kondapur'],
  });
}

void main() {
  testWidgets('three questions under a preview that fills in as you answer', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: HostPlanScreen(repository: _FakeRepo())));
    await tester.pumpAndSettle();

    // Preview starts as placeholders; nothing can be published yet.
    expect(find.text('Your plan’s name'), findsOneWidget);
    expect(find.text('Pick a time'), findsOneWidget);
    expect(find.text('What are you hosting?'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    // No title field until a kind of plan is picked, so hints always fit.
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Sports'));
    await tester.pumpAndSettle();
    expect(find.text('What are you playing?'), findsOneWidget);

    // Typing the title updates the card live.
    await tester.enterText(find.byType(TextField).first, 'Sunday padel doubles');
    await tester.pumpAndSettle();
    expect(find.text('Your plan’s name'), findsNothing);
    expect(find.text('Sunday padel doubles'), findsWidgets);
  });
}
