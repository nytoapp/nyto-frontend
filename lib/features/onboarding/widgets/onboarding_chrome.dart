import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Cream shell shared by every onboarding, auth and verification step:
/// back button + progress on top, one question in the middle, one ink pill
/// pinned at the bottom. Styled with the app-wide design system (ds_ui).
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
        systemNavigationBarColor: DsColors.canvas,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      // Text fields, pickers and sheets inside every step pick up the app-wide
      // design system, not the legacy theme.
      child: Theme(
        data: DsTheme.of(Theme.of(context)),
        child: Scaffold(
          backgroundColor: DsColors.canvas,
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
                          DsIconButton(
                            LucideIcons.arrowLeft,
                            size: 44,
                            tooltip: 'Back',
                            onTap:
                                onBack ??
                                () => Navigator.of(context).maybePop(),
                          )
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
                                    style: DsText.micro
                                        .c(DsColors.muted)
                                        .copyWith(
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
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
                    // Content that scrolls under the footer fades out instead of
                    // being cut off at a hard edge.
                    child: footer == null ? child : _BottomFade(child: child),
                  ),
                ),
                if (footer != null)
                  DecoratedBox(
                    decoration: const BoxDecoration(color: DsColors.canvas),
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
      ),
    );
  }
}

/// Hairline progress track with the brand gradient fill. When [from] is given the fill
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
      borderRadius: BorderRadius.circular(DsRadius.pill),
      child: SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: DsColors.cream),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0.0, 1.0),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: DsGradients.brand,
                  borderRadius: BorderRadius.all(
                    Radius.circular(DsRadius.pill),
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
              style: DsText.eyebrow.c(DsColors.terracotta),
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
        ],
        NytoReveal(
          child: Semantics(
            header: true,
            child: Text(text, style: DsText.title1.c(DsColors.ink)),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: NytoSpace.sm),
          NytoReveal(
            index: 1,
            child: Text(subtitle!, style: DsText.body.c(DsColors.muted)),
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
    return DsButton(
      label,
      icon: icon,
      loading: loading,
      expand: true,
      onTap: active ? onPressed : null,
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
            child: Text(label, style: DsText.button.c(DsColors.muted)),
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

/// Softens the bottom edge of a scrollable step body where it meets the footer.
class _BottomFade extends StatelessWidget {
  const _BottomFade({required this.child});

  final Widget child;

  static const double _fade = 28;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final stop = bounds.height <= _fade ? 0.0 : 1 - _fade / bounds.height;
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.black, Colors.black, Colors.transparent],
          stops: [0, stop, 1],
        ).createShader(bounds);
      },
      child: child,
    );
  }
}
