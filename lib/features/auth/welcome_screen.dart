import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:nyto_app/core/widgets/nyto_balanced_text.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/media/welcome_video_clip.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/auth/sign_in_screen.dart';
import 'package:nyto_app/features/onboarding/onboarding_flow.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';
import 'package:video_player/video_player.dart';

/// Screen 2 — cinematic welcome: 4-clip carousel, synced copy, CTA stack.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    this.preloadedSession,
    this.preloadedFirst,
    this.preloadedAssetPath,
    this.fromSplashHandoff = false,
  });

  /// Full carousel warmed on splash (preferred).
  final WelcomeCarouselSession? preloadedSession;

  /// Legacy: first clip only — rest load on welcome.
  final VideoPlayerController? preloadedFirst;
  final String? preloadedAssetPath;

  /// Splash → welcome instant swap: welcome is fully painted on first frame.
  final bool fromSplashHandoff;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  WelcomeCarouselSession? _session;
  WelcomeCarouselController? _carousel;
  bool _useVideo = false;
  bool _uiReady = false;
  bool _ownsSession = true;
  late final AnimationController _enter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _setSystemUi();
    _uiReady = true;
    _enter.value = 1;

    final preSession = widget.preloadedSession;
    if (preSession != null && preSession.controllers.isNotEmpty) {
      _session = preSession;
      _useVideo = true;
      _ownsSession = true;
      _startCarousel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _revealUi();
      });
    } else if (widget.fromSplashHandoff &&
        widget.preloadedFirst != null &&
        widget.preloadedFirst!.value.isInitialized) {
      _primeHandoffFromSplash(
        widget.preloadedFirst!,
        widget.preloadedAssetPath,
      );
      _ownsSession = true;
      _uiReady = true;
      _enter.value = 1.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_loadFullCarouselInBackground(
          widget.preloadedFirst!,
          widget.preloadedAssetPath,
        ));
      });
    } else if (widget.preloadedFirst != null &&
        widget.preloadedFirst!.value.isInitialized) {
      unawaited(_bootstrapWithFirstClip(
        widget.preloadedFirst!,
        widget.preloadedAssetPath,
      ));
    } else {
      unawaited(_bootMedia());
    }
  }

  void _primeHandoffFromSplash(
    VideoPlayerController first,
    String? assetPath,
  ) {
    WelcomeClipConfig clip = WelcomeVideoClip.clips.first;
    if (assetPath != null) {
      for (final c in WelcomeVideoClip.clips) {
        if (c.assetPath == assetPath) {
          clip = c;
          break;
        }
      }
    }
    _session = WelcomeCarouselSession(
      clips: [clip],
      controllers: [first],
    );
    _ownsSession = false;
    _useVideo = true;
    _startCarousel();
  }

  Future<void> _bootstrapWithFirstClip(
    VideoPlayerController first,
    String? assetPath,
  ) async {
    final available = await WelcomeVideoClip.availableClips();
    if (!mounted || available.isEmpty) return;

    final clip = available.firstWhere(
      (c) => assetPath == null || c.assetPath == assetPath,
      orElse: () => available.first,
    );

    _session = WelcomeCarouselSession(
      clips: [clip],
      controllers: [first],
    );
    _ownsSession = false;
    _useVideo = true;
    _startCarousel();

    if (!mounted) return;
    _revealUi();

    unawaited(_loadFullCarouselInBackground(first, assetPath));
  }

  Future<void> _loadFullCarouselInBackground(
    VideoPlayerController first,
    String? assetPath,
  ) async {
    final full = await WelcomeVideoClip.createCarousel(
      preloadedFirst: first,
      preloadedAssetPath: assetPath,
    );
    if (!mounted || full == null) return;

    final currentCount = _session?.controllers.length ?? 0;
    if (full.controllers.length <= currentCount) return;

    _session = full;
    _ownsSession = true;

    if (_carousel != null && currentCount >= 1) {
      await _carousel!.absorbSession(full);
    } else {
      _startCarousel();
    }

    if (mounted) setState(() {});
  }

  void _setSystemUi() {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  Future<void> _bootMedia() async {
    final warmed = await WelcomeVideoClip.warmFirstClip();
    if (!mounted) {
      if (warmed != null) await warmed.controller.dispose();
      return;
    }
    if (warmed == null) return;
    _primeHandoffFromSplash(warmed.controller, warmed.assetPath);
    _ownsSession = true;
    setState(() => _useVideo = true);
    unawaited(_loadFullCarouselInBackground(
      warmed.controller,
      warmed.assetPath,
    ));
  }

  void _startCarousel() {
    final session = _session;
    if (session == null) return;
    _carousel?.dispose();
    _carousel = WelcomeCarouselController(
      session: session,
      vsync: this,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _carousel?.resumePlayback();
    });
  }

  Future<void> _disposeSession(
    WelcomeCarouselSession session, {
    VideoPlayerController? keep,
  }) async {
    await WelcomeVideoClip.disposeSession(session, keep: keep);
  }

  void _revealUi() {
    if (!mounted) return;
    setState(() => _uiReady = true);
    _enter.forward(from: 0);
  }

  void _goSignUp() {
    Navigator.of(context).push(onboardingRoute(const OnboardingFlow()));
  }

  void _goSignIn() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _carousel?.resumePlayback();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _carousel?.dispose();
    if (_ownsSession && _session != null) {
      unawaited(_disposeSession(_session!));
    }
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
    final lift = Tween<double>(begin: 18, end: 0).animate(fade);
    final carousel = _carousel;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.brandInk,
        extendBody: true,
        extendBodyBehindAppBar: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (carousel != null && _useVideo)
              _CarouselBackdrop(carousel: carousel)
            else
              const ColoredBox(color: Color(0xFF05070A)),
            // The scrim and CTAs always render: if the clips fail to decode,
            // the guest must still be able to get started or sign in.
            const _CinematicScrim(),
            SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TopBar(carousel: _useVideo ? carousel : null),
                      const Spacer(),
                      AnimatedBuilder(
                        animation: _enter,
                        builder: (context, child) {
                          return Opacity(
                            opacity: _uiReady ? fade.value : 0,
                            child: Transform.translate(
                              offset: Offset(0, lift.value),
                              child: child,
                            ),
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (carousel != null && _useVideo)
                              _SlideCopy(carousel: carousel)
                            else
                              _CopyBlock(
                                headline:
                                    WelcomeVideoClip.clips.first.headline,
                                caption: WelcomeVideoClip.clips.first.caption,
                              ),
                            const SizedBox(height: NytoSpace.xxl),
                            NytoButton(
                              label: 'Get started',
                              variant: NytoButtonVariant.onDark,
                              onPressed: _goSignUp,
                            ),
                            const SizedBox(height: 10),
                            _SecondaryCta(
                              label: 'I already have an account',
                              onTap: _goSignIn,
                            ),
                            const SizedBox(height: NytoSpace.md),
                            const _LegalLine(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CarouselBackdrop extends StatelessWidget {
  const _CarouselBackdrop({required this.carousel});

  final WelcomeCarouselController carousel;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: carousel.crossfade,
      builder: (context, _) {
        final t = carousel.isTransitioning ? carousel.crossfade.value : 0.0;
        final active = carousel.activeIndex;
        final incoming = carousel.incomingIndex;

        return Stack(
          fit: StackFit.expand,
          children: [
            _VideoFill(
              controller: carousel.controllers[active],
              opacity: 1 - t,
            ),
            if (carousel.isTransitioning)
              _VideoFill(
                controller: carousel.controllers[incoming],
                opacity: t,
              ),
          ],
        );
      },
    );
  }
}

class _VideoFill extends StatefulWidget {
  const _VideoFill({
    required this.controller,
    required this.opacity,
  });

  final VideoPlayerController controller;
  final double opacity;

  @override
  State<_VideoFill> createState() => _VideoFillState();
}

class _VideoFillState extends State<_VideoFill> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onVideo);
  }

  @override
  void didUpdateWidget(covariant _VideoFill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onVideo);
      widget.controller.addListener(_onVideo);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onVideo);
    super.dispose();
  }

  void _onVideo() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (!controller.value.isInitialized) {
      return const ColoredBox(color: NytoColors.brandInk);
    }

    final vw = controller.value.size.width;
    final vh = controller.value.size.height;
    if (vw <= 0 || vh <= 0) {
      return const ColoredBox(color: NytoColors.brandInk);
    }

    return Opacity(
      opacity: widget.opacity.clamp(0.0, 1.0),
      child: ColoredBox(
        color: NytoColors.brandInk,
        child: SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: vw,
              height: vh,
              child: VideoPlayer(controller),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copy synced to video crossfade — swaps at 50% (same moment as dominant video).
class _SlideCopy extends StatelessWidget {
  const _SlideCopy({required this.carousel});

  final WelcomeCarouselController carousel;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: carousel.crossfade,
      builder: (context, _) {
        final clip = carousel.clips[carousel.displayClipIndex];

        return _CopyBlock(
          key: ValueKey(carousel.displayClipIndex),
          headline: clip.headline,
          caption: clip.caption,
        );
      },
    );
  }
}

class _CopyBlock extends StatelessWidget {
  const _CopyBlock({
    super.key,
    required this.headline,
    required this.caption,
  });

  final String headline;
  final String caption;

  static final _shadow = [
    Shadow(
      color: Colors.black.withValues(alpha: 0.35),
      blurRadius: 16,
      offset: const Offset(0, 2),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            headline,
            textAlign: TextAlign.center,
            style: NytoText.display.copyWith(
              fontSize: 36,
              height: 1.1,
              color: Colors.white,
              shadows: _shadow,
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
          NytoBalancedText(
            caption,
            style: NytoText.body.copyWith(
              color: Colors.white.withValues(alpha: 0.86),
              shadows: _shadow,
            ),
          ),
        ],
      ),
    );
  }
}

class _CinematicScrim extends StatelessWidget {
  const _CinematicScrim();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0.42),
              Colors.black.withValues(alpha: 0.12),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.15),
              Colors.black.withValues(alpha: 0.72),
              Colors.black.withValues(alpha: 0.94),
              Colors.black,
            ],
            stops: const [0.0, 0.14, 0.28, 0.48, 0.62, 0.78, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Quiet outline pill for dark media — pairs with the white primary.
class _SecondaryCta extends StatelessWidget {
  const _SecondaryCta({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: NytoPressable(
        onTap: onTap,
        child: Container(
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(NytoRadius.pill),
            border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
          ),
          child: Text(
            label,
            style: NytoText.button.copyWith(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Legal line. Plain text — there are no Terms / Privacy pages to link to
/// yet, and underlined words that do nothing read as broken.
class _LegalLine extends StatelessWidget {
  const _LegalLine();

  @override
  Widget build(BuildContext context) {
    final base = NytoText.caption.copyWith(
      height: 1.5,
      color: Colors.white.withValues(alpha: 0.7),
    );
    final strong = base.copyWith(
      color: Colors.white.withValues(alpha: 0.92),
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          const TextSpan(text: 'By continuing you agree to our '),
          TextSpan(text: 'Terms', style: strong),
          const TextSpan(text: ', '),
          TextSpan(text: 'Privacy Policy', style: strong),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Community Guidelines', style: strong),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// Brand mark plus story-style progress for the four clips.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.carousel});

  final WelcomeCarouselController? carousel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _StoryProgress(carousel: carousel),
        const SizedBox(height: 18),
        const _Wordmark(height: 20),
      ],
    );
  }
}

/// The manager's NYTO wordmark, letters only (tagline cropped away).
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    // Letters span x 0.150-0.812, y 0.20-0.69 of the 2240x880 artwork.
    final imgW = height / 0.49 / (880 / 2240);
    final imgH = imgW * 880 / 2240;
    return Semantics(
      label: 'NYTO',
      child: SizedBox(
        width: imgW * 0.662,
        height: height,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: imgW,
            maxWidth: imgW,
            minHeight: imgH,
            maxHeight: imgH,
            child: Transform.translate(
              offset: Offset(-imgW * 0.150, -imgH * 0.20),
              child: const Image(
                image: AssetImage('assets/brand/nyto_logo_wordmark.png'),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.high,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryProgress extends StatefulWidget {
  const _StoryProgress({required this.carousel});

  final WelcomeCarouselController? carousel;

  @override
  State<_StoryProgress> createState() => _StoryProgressState();
}

class _StoryProgressState extends State<_StoryProgress>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) {
    if (mounted) setState(() {});
  })..start();

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  double _progressOf(WelcomeCarouselController c) {
    final i = c.activeIndex;
    if (i >= c.controllers.length) return 0;
    final v = c.controllers[i].value;
    if (!v.isInitialized) return 0;
    final end = c.clips[i].loopEnd.inMilliseconds;
    final total = end > 0 ? end : v.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (v.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.carousel;
    final count = WelcomeVideoClip.clips.length;
    final shown = c?.displayClipIndex ?? 0;
    final p = c == null ? 0.0 : _progressOf(c);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 2.5,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: Colors.white.withValues(alpha: 0.28)),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: i < shown ? 1 : (i == shown ? p : 0),
                        child: const ColoredBox(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
