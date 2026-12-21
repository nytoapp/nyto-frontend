import 'package:flutter/material.dart';

/// App-wide navigator handle.
///
/// Used for navigation that must survive the widget that started it, such as
/// signing out: flipping to guest mode tears down the member-only tabs, so a
/// tab's own context is gone before it could route anywhere.
class AppNavigator {
  AppNavigator._();

  static final GlobalKey<NavigatorState> key = GlobalKey<NavigatorState>();

  /// Clears the stack and shows [page] as the only route.
  static Future<void> resetTo(Widget page) async {
    final nav = key.currentState;
    if (nav == null) return;
    await nav.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => page), (_) => false);
  }
}
