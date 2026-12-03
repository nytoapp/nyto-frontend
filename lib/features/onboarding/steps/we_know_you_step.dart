import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Reflects back what we heard — proof the questions were worth answering.
class WeKnowYouStep extends StatefulWidget {
  const WeKnowYouStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<WeKnowYouStep> createState() => _WeKnowYouStepState();
}

class _WeKnowYouStepState extends State<WeKnowYouStep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _check;

  @override
  void initState() {
    super.initState();
    _check = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _check.value = 1;
    } else if (_check.value == 0 && !_check.isAnimating) {
      _check.forward();
    }
  }

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  String get _name {
    final n = widget.data.firstName.trim();
    return n.isEmpty || n == 'Guest' ? '' : n;
  }

  String get _blurb {
    final topic = widget.data.interestLabelHint;
    final energy = widget.data.socialEnergy;
    if (energy == 'introverted') {
      return 'We’ll look for smaller tables with room to breathe — and you’ll probably end up talking about $topic.';
    }
    if (energy == 'extroverted') {
      return 'We’ll seat you where the conversation is lively — you’ll probably land on $topic before dessert.';
    }
    return 'We’ll find a group that fits. You’ll probably end up talking about $topic.';
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final evenings = data.nightPreferenceLabels;
    final interests = data.interestLabels;
    final energy = data.socialEnergyLabel;
    final checkT = CurvedAnimation(parent: _check, curve: Curves.easeOutCubic);

    return OnboardingScaffold(
      step: 10,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: 'Continue',
        onPressed: widget.onContinue,
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          const SizedBox(height: NytoSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: FadeTransition(
              opacity: checkT,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.85, end: 1).animate(checkT),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: NytoColors.cta,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 28,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.xl),
          OnboardingTitle(
            _name.isEmpty
                ? 'We know you a little better now'
                : '$_name, we know you a little better now',
            subtitle: _blurb,
          ),
          const SizedBox(height: NytoSpace.xxl),
          NytoReveal(
            index: 3,
            child: NytoCard(
              padding: const EdgeInsets.symmetric(
                horizontal: NytoSpace.md,
                vertical: NytoSpace.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (evenings.isNotEmpty)
                    _SummaryRow(
                      icon: Icons.restaurant_rounded,
                      label: 'Evenings',
                      tags: evenings,
                    ),
                  if (energy != null) ...[
                    if (evenings.isNotEmpty) const NytoDivider(),
                    _SummaryRow(
                      icon: Icons.graphic_eq_rounded,
                      label: 'Energy',
                      tags: [energy],
                    ),
                  ],
                  if (interests.isNotEmpty) ...[
                    if (evenings.isNotEmpty || energy != null)
                      const NytoDivider(),
                    _SummaryRow(
                      icon: Icons.favorite_border_rounded,
                      label: 'Into',
                      tags: interests,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
          NytoReveal(
            index: 4,
            child: Text(
              'You can fine-tune all of this in your profile.',
              style: NytoText.caption,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.tags,
  });

  final IconData icon;
  final String label;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: ${tags.join(', ')}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NytoIconTile(icon: icon, size: 36, accent: true),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(), style: NytoText.eyebrow),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in tags) NytoTag(t, tone: NytoTagTone.neutral),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
