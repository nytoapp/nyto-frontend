import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// End of the verification flow.
///
/// [inReview] = details were sent but the server hasn't approved them yet
/// (production KYC is reviewed by a person). Never claims "verified" then.
class VerificationSuccessScreen extends StatefulWidget {
  const VerificationSuccessScreen({super.key, this.inReview = false});

  final bool inReview;

  @override
  State<VerificationSuccessScreen> createState() =>
      _VerificationSuccessScreenState();
}

class _VerificationSuccessScreenState extends State<VerificationSuccessScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!widget.inReview) HapticFeedback.mediumImpact();
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.inReview;
    final enter = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
    );
    final ring = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.2, 1, curve: Curves.easeOutCubic),
    );

    final steps = review
        ? const [
            (Icons.check_rounded, 'ID and selfie sent', true),
            (
              Icons.hourglass_top_rounded,
              'A NYTO teammate reviews them',
              false,
            ),
            (Icons.verified_outlined, 'Your status updates in Profile', false),
          ]
        : const [
            (Icons.check_rounded, 'ID document', true),
            (Icons.check_rounded, 'Live selfie', true),
            (Icons.check_rounded, 'Approved', true),
          ];

    return OnboardingScaffold(
      step: 1,
      totalSteps: 1,
      showProgress: false,
      showBack: false,
      footer: NytoButton(
        label: review ? 'Done' : 'Continue',
        onPressed: () => Navigator.of(context).pop(!review),
      ),
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(child: _content(review, enter, ring, steps)),
          ),
        ),
      ),
    );
  }

  Widget _content(
    bool review,
    Animation<double> enter,
    Animation<double> ring,
    List<(IconData, String, bool)> steps,
  ) {
    return Column(
      children: [
        const Spacer(flex: 2),
        ExcludeSemantics(
          child: SizedBox(
            width: 152,
            height: 152,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // One quiet pulse ring — confirms, doesn't loop.
                AnimatedBuilder(
                  animation: ring,
                  builder: (_, __) => Opacity(
                    opacity: (1 - ring.value).clamp(0.0, 1.0) * 0.5,
                    child: Container(
                      width: 96 + 56 * ring.value,
                      height: 96 + 56 * ring.value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: NytoColors.moss, width: 2),
                      ),
                    ),
                  ),
                ),
                ScaleTransition(
                  scale: Tween<double>(begin: 0.86, end: 1).animate(enter),
                  child: FadeTransition(
                    opacity: enter,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: review ? NytoColors.mossSoft : NytoColors.moss,
                        boxShadow: review ? null : NytoShadow.hero,
                      ),
                      child: Icon(
                        review
                            ? Icons.hourglass_top_rounded
                            : Icons.verified_rounded,
                        size: 44,
                        color: review ? NytoColors.moss : Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: NytoSpace.xl),
        FadeTransition(
          opacity: enter,
          child: Column(
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  review ? 'Thanks — we’re on it' : 'You’re verified.',
                  textAlign: TextAlign.center,
                  style: NytoText.title1,
                ),
              ),
              const SizedBox(height: NytoSpace.sm),
              Text(
                review
                    ? 'We’re matching your selfie to your ID. You can keep browsing while we check.'
                    : 'You’re cleared to book and join any plan.',
                textAlign: TextAlign.center,
                style: NytoText.callout.copyWith(fontSize: 15),
              ),
              const SizedBox(height: NytoSpace.xl),
              NytoCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: NytoSpace.md,
                  vertical: NytoSpace.xxs,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < steps.length; i++) ...[
                      if (i > 0) const NytoDivider(indent: 40),
                      MergeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: NytoSpace.sm,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: steps[i].$3
                                      ? NytoColors.mossSoft
                                      : NytoColors.surfaceSoft,
                                ),
                                child: Icon(
                                  steps[i].$1,
                                  size: 15,
                                  color: steps[i].$3
                                      ? NytoColors.moss
                                      : NytoColors.subtext,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  steps[i].$2,
                                  style: NytoText.body.copyWith(
                                    color: steps[i].$3
                                        ? NytoColors.headline
                                        : NytoColors.subtext,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const Spacer(flex: 3),
      ],
    );
  }
}
