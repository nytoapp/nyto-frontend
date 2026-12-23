import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/app.dart';
import 'package:nyto_app/features/splash/live_city_opening.dart';
import 'package:nyto_app/features/splash/nyto_brand_splash.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});

    // No keystore in a unit test: report "nothing stored" so the app treats
    // this as a fresh install rather than a storage failure.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => call.method == 'readAll' ? <String, String>{} : null,
    );
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), null);
  });

  testWidgets('with no session, the logo plays and then the live city screen opens', (tester) async {
    await tester.pumpWidget(const NytoApp(signedIn: false));
    expect(find.byType(NytoBrandSplash), findsOneWidget);
    expect(find.byType(LiveCityOpening), findsNothing);

    // Intro, the short hold and the lift-away, then the fade into the city.
    await tester.pump(NytoBrandSplash.intro + const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(LiveCityOpening), findsOneWidget);
    expect(find.text('Explore plans'), findsOneWidget);
  });
}
