import 'package:flutter/material.dart';
import 'package:nyto_app/core/navigation/app_navigator.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_status_bar_veil.dart';
import 'package:nyto_app/features/splash/splash_screen.dart';

class NytoApp extends StatefulWidget {
  const NytoApp({super.key, required this.signedIn});

  final bool signedIn;

  @override
  State<NytoApp> createState() => _NytoAppState();
}

class _NytoAppState extends State<NytoApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    DsMode.dark.addListener(_onMode);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    DsMode.dark.removeListener(_onMode);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Colours are read from [DsMode] while building, and many widgets are
  /// const, so a normal rebuild would leave them in the old mode. Reassembling
  /// rebuilds every element in place: the new palette everywhere, with every
  /// screen, scroll position and form kept.
  void _onMode() {
    setState(() {});
    WidgetsBinding.instance.reassembleApplication();
  }

  @override
  void didChangePlatformBrightness() => DsMode.syncSystem();

  @override
  Widget build(BuildContext context) {
    final signedIn = widget.signedIn;
    return MaterialApp(
      navigatorKey: AppNavigator.key,
      title: 'NYTO',
      debugShowCheckedModeBanner: false,
      theme: DsTheme.of(AppTheme.dark),
      themeAnimationDuration: Duration.zero,
      navigatorObservers: [NytoStatusBarVeil.observer],
      builder: (context, child) => NytoStatusBarVeil(child: child ?? const SizedBox.shrink()),
      // The logo always opens the app; it then hands over to home or the city.
      home: SessionResume(guest: !signedIn),
    );
  }
}
