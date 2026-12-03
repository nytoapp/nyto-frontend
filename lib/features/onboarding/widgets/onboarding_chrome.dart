import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Linen shell shared by every onboarding, auth and verification step:
/// back button + progress on top, one question in the middle, one ink pill
/// pinned at the bottom.
class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,
    required this.step,
    required this.totalSteps,
    required this.child,
    this.onBack,
    this.footer,
    this.showProgress = true,
    this.resizeForKeyboard = false,
    this.showBack = true,
  });

  final int step;
  final int totalSteps;
  final Widget child;
  final VoidCallback? onBack;
  final Widget? footer;
  final bool showProgress;
  final bool resizeForKeyboard;

  /// When false, the leading control is an invisible spacer (auth boundary).
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final total = totalSteps <= 0 ? 1 : totalSteps;
    final progress = (step / total).clamp(0.0, 1.0);
    final previous = ((step - 1) / total).clamp(0.0, 1.0);
    // Verification reuses this shell past the last onboarding step.
    final shownStep = step.clamp(0, total);
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: NytoColors.ground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        resizeToAvoidBottomInset: resizeForKeyboard,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 24, 0),
                  child: Row(
                    children: [
                      if (showBack)
                        NytoBackButton(onPressed: onBack)
                      else
                        const SizedBox(width: 44, height: 44),
                      const SizedBox(width: NytoSpace.sm),
                      Expanded(
                        child: showProgress
                            ? Semantics(
                                label: 'Step $shownStep of $total',
                                child: OnboardingProgressBar(
                                  progress: progress,
                                  from: previous,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(width: NytoSpace.sm),
                      SizedBox(
                        width: 40,
                        child: showProgress
                            ? ExcludeSemantics(
                                child: Text(
                                  '$shownStep/$total',
                                  textAlign: TextAlign.right,
                                  style: NytoText.mono.copyWith(
                                    fontSize: 12,
                                    color: NytoColors.muted,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, NytoSpace.md, 24, 0),
                  child: child,
                ),
              ),
              if (footer != null)
                DecoratedBox(
                  decoration: const BoxDecoration(color: NytoColors.ground),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      NytoSpace.sm,
                      24,
                      keyboardUp && resizeForKeyboard
                          ? NytoSpace.sm
                          : NytoSpace.md + bottomSafe,
                    ),
                    child: footer!,
                  ),
                )
              else
                SizedBox(height: bottomSafe),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hairline progress track with a forest fill. When [from] is given the fill
/// eases from the previous step's position so each page feels like a step
/// forward rather than a jump.
class OnboardingProgressBar extends StatelessWidget {
  const OnboardingProgressBar({super.key, required this.progress, this.from});

  final double progress;
  final double? from;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.04, 1.0);
    final start = (from ?? progress).clamp(0.04, 1.0);
    final reduce = MediaQuery.disableAnimationsOf(context);

    // No `from`: the caller drives the value itself (e.g. per frame).
    if (from == null || reduce) return _track(target);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: start, end: target),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => _track(value),
    );
  }

  Widget _track(double value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(NytoRadius.pill),
      child: SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: NytoColors.surfaceHighlight),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: NytoColors.cta,
                  borderRadius: BorderRadius.all(
                    Radius.circular(NytoRadius.pill),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Big serif question + one line of supporting copy. Enters with a soft
/// staggered rise.
class OnboardingTitle extends StatelessWidget {
  const OnboardingTitle(this.text, {super.key, this.subtitle, this.eyebrow});

  final String text;
  final String? subtitle;

  /// Optional small caps line above the title.
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          NytoReveal(
            child: Text(
              eyebrow!.toUpperCase(),
              style: NytoText.eyebrow.copyWith(color: NytoColors.cta),
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
        ],
        NytoReveal(
          child: Semantics(
            header: true,
            child: Text(text, style: NytoText.title1),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: NytoSpace.sm),
          NytoReveal(
            index: 1,
            child: Text(
              subtitle!,
              style: NytoText.body.copyWith(color: NytoColors.subtext),
            ),
          ),
        ],
      ],
    );
  }
}

/// The one ink pill per screen.
class NytoPrimaryButton extends StatelessWidget {
  const NytoPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool enabled;

  /// Spinner in place of the label; taps are blocked.
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final active = enabled && onPressed != null;
    return NytoButton(
      label: label,
      icon: icon,
      loading: loading,
      onPressed: active ? onPressed : null,
    );
  }
}

/// Quiet secondary action under the primary pill ("Maybe later").
class NytoGhostButton extends StatelessWidget {
  const NytoGhostButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: NytoPressable(
        onTap: onPressed,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              label,
              style: NytoText.button.copyWith(
                fontSize: 15,
                color: NytoColors.subtext,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Onboarding page turn — calm fade with a short rise (motion spec 7.7).
Route<T> onboardingRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => page,
    transitionDuration: const Duration(milliseconds: 340),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final enter = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final leave = CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: enter,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(enter),
          child: FadeTransition(
            opacity: Tween<double>(begin: 1, end: 0.6).animate(leave),
            child: child,
          ),
        ),
      );
    },
  );
}
