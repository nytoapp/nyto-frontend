import 'package:flutter/material.dart';
import 'package:nyto_app/core/navigation/app_navigator.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_status_bar_veil.dart';
import 'package:nyto_app/features/splash/live_city_opening.dart';
import 'package:nyto_app/features/splash/splash_screen.dart';

class NytoApp extends StatelessWidget {
  const NytoApp({super.key, required this.signedIn});

  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppNavigator.key,
      title: 'NYTO',
      debugShowCheckedModeBanner: false,
      theme: DsTheme.of(AppTheme.dark),
      navigatorObservers: [NytoStatusBarVeil.observer],
      builder: (context, child) => NytoStatusBarVeil(child: child ?? const SizedBox.shrink()),
      home: signedIn ? const SessionResume() : const LiveCityOpening(),
    );
  }
}
