import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/app.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/auth/guest_session.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  // Draw behind the system bars and drop Android's dark nav-bar scrim so the
  // paper canvas runs edge to edge (Android 15+ enforces edge-to-edge).
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
    ),
  );
  await DsMode.load();
  await rootBundle.load('assets/brand/nyto_logo_wordmark.png');
  final signedIn = await apiClient.hasSession();
  if (signedIn) GuestSession.markSignedIn();
  runApp(NytoApp(signedIn: signedIn));
}
