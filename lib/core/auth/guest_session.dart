import 'package:flutter/foundation.dart';

/// Whether the person using the app has an account session or is browsing
/// as a guest.
///
/// Guests can open the app, browse Explore and read plan pages. Anything that
/// acts as a member (joining, hosting, chats, passes, profile) asks them to
/// sign in first, in place, without leaving the screen they are on.
class GuestSession {
  GuestSession._();

  static final ValueNotifier<bool> _signedIn = ValueNotifier<bool>(false);

  /// Listen to rebuild when someone signs in or out.
  static ValueListenable<bool> get listenable => _signedIn;

  static bool get isSignedIn => _signedIn.value;
  static bool get isGuest => !_signedIn.value;

  static void markSignedIn() => _signedIn.value = true;
  static void markSignedOut() => _signedIn.value = false;
}
