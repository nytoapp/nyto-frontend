import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/app/session.dart';
import 'package:nyto_app/core/auth/auth_repository.dart';
import 'package:nyto_app/core/media/welcome_video_clip.dart';
import 'package:nyto_app/features/auth/welcome_screen.dart';
import 'package:nyto_app/features/home/home_screen.dart';
import 'package:nyto_app/features/onboarding/day_card_onboarding.dart';
import 'package:nyto_app/features/onboarding/onboarding_flow.dart';
import 'package:nyto_app/features/splash/live_city_opening.dart';
import 'package:nyto_app/features/splash/nyto_brand_splash.dart';
import 'package:video_player/video_player.dart';

/// Signed-in open. Finished profiles go home. An unfinished signup
/// is cleared so the app opens on the welcome screen.
class SessionResume extends StatefulWidget {
  const SessionResume({super.key, this.guest = false});

  /// No saved session: play the logo, then open the live city screen.
  final bool guest;

  @override
  State<SessionResume> createState() => _SessionResumeState();
}

class _SessionResumeState extends State<SessionResume> {
  bool _routed = false;
  bool _leaving = false;
  final Future<void> _introDone = Future<void>.delayed(NytoBrandSplash.intro + const Duration(milliseconds: 500));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_route());
    });
  }

  Future<void> _route() async {
    if (!mounted || _routed) return;

    Future<void> go(Widget screen) async {
      if (!mounted || _routed) return;
      _routed = true;
      // Let the logo finish arriving, then lift it away into the app.
      await _introDone;
      if (!mounted) return;
      setState(() => _leaving = true);
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      Navigator.of(context).pushReplacement(_fadeRoute(screen));
    }

    if (widget.guest) {
      await go(const LiveCityOpening());
      return;
    }

    try {
      // Strict check: null only when the server says the session is gone.
      // No signal or a slow server throws instead, and keeps the session.
      final user = await authRepository.currentUser();
      if (!mounted || _routed) return;

      // Dead/expired session must never open Home.
      if (user == null) {
        try {
          await NytoSession.signOut();
        } catch (_) {}
        await go(const LiveCityOpening());
        return;
      }

      if (onboardingNeedsCompletion(user)) {
        // Verified but not finished: resume at the first unanswered profile
        // step. The number is already proven, so never ask for a code again.
        await go(DayCardOnboarding(user: user));
        return;
      }

      await go(const HomeScreen());
    } catch (_) {
      // Couldn't reach NYTO (no signal, server restarting). The session is
      // still valid: open the app and let each screen offer "Try again",
      // never sign the member out for a bad connection.
      if (mounted && !_routed) await go(const HomeScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NytoBrandSplash.ink,
      body: NytoBrandSplash(leaving: _leaving),
    );
  }
}

PageRoute<void> _fadeRoute(Widget screen) => PageRouteBuilder<void>(
  opaque: true,
  transitionDuration: const Duration(milliseconds: 650),
  reverseTransitionDuration: Duration.zero,
  pageBuilder: (_, __, ___) => screen,
  transitionsBuilder: (_, a, __, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
    child: child,
  ),
);

/// Original NYTO mark. Shown the moment the app opens, then the video.
class NytoOpening extends StatefulWidget {
  const NytoOpening({super.key});

  @override
  State<NytoOpening> createState() => _NytoOpeningState();
}

class _NytoOpeningState extends State<NytoOpening> {
  /// Total time the logo is on screen before the videos.
  static const _hold = Duration(milliseconds: 4400);
  Timer? _holdTimer;
  bool _left = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    const already = Duration.zero;
    final started = DateTime.now();
    // Decode clip one behind the logo but keep it paused on frame 0.
    final warmed = await WelcomeVideoClip.warmFirstClip(play: false);
    if (!mounted || _left) {
      await warmed?.controller.dispose();
      return;
    }
    final remain = _hold - already - DateTime.now().difference(started);
    if (remain <= Duration.zero) {
      _showVideo(warmed);
      return;
    }
    _holdTimer = Timer(remain, () {
      if (!mounted || _left) return;
      _showVideo(warmed);
    });
  }

  void _showVideo(({VideoPlayerController controller, String assetPath})? warmed) {
    if (!mounted || _left) return;
    _left = true;
    setState(() => _leaving = true);
    // Start clip one now, from 0:00, so it plays whole after the logo.
    final first = warmed?.controller;
    if (first != null) {
      unawaited(first.seekTo(Duration.zero).then((_) => first.play()));
    }
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        _fadeRoute(
          WelcomeScreen(preloadedFirst: warmed?.controller, preloadedAssetPath: warmed?.assetPath, fromSplashHandoff: warmed != null),
        ),
      );
    });
  }

  @override
  void dispose() {
    _left = true;
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NytoBrandSplash.ink,
      body: NytoBrandSplash(leaving: _leaving),
    );
  }
}
