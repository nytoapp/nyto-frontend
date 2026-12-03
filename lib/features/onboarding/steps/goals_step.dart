import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Step 1 — what someone wants out of NYTO. Up to two.
class GoalsStep extends StatefulWidget {
  const GoalsStep({super.key, required this.data, required this.onContinue});

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<GoalsStep> createState() => _GoalsStepState();
}

class _GoalsStepState extends State<GoalsStep> {
  static const _max = 2;

  void _toggle(String id) {
    final goals = widget.data.goals;
    if (goals.contains(id)) {
      setState(() => goals.remove(id));
      return;
    }
    if (goals.length >= _max) {
      HapticFeedback.lightImpact();
      showNytoToast(context, 'Two is the limit. Tap one to swap it out.');
      return;
    }
    setState(() => goals.add(id));
  }

  static IconData _iconFor(String id) => switch (id) {
        'discover' => Icons.explore_rounded,
        'meet' => Icons.handshake_rounded,
        'join' => Icons.groups_rounded,
        'build' => Icons.flag_rounded,
        _ => Icons.shuffle_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final count = widget.data.goals.length;
    final canContinue = count > 0;

    return OnboardingScaffold(
      step: 1,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: 'Continue',
        enabled: canContinue,
        onPressed: canContinue ? widget.onContinue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OnboardingTitle(
            'What brings you to NYTO?',
            subtitle: 'Pick up to two. You can change this later.',
          ),
          const SizedBox(height: NytoSpace.xl),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: NytoSpace.md),
              itemCount: OnboardingOptions.goals.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final g = OnboardingOptions.goals[i];
                final selected = widget.data.goals.contains(g.id);
                return NytoReveal(
                  index: i + 2,
                  child: _GoalTile(
                    label: g.label,
                    hint: g.hint,
                    icon: _iconFor(g.id),
                    selected: selected,
                    dimmed: !selected && count >= _max,
                    onTap: () => _toggle(g.id),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.label,
    required this.hint,
    required this.icon,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final String label;
  final String hint;
  final IconData icon;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label. $hint',
      excludeSemantics: true,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        opacity: dimmed ? 0.5 : 1,
        child: NytoCard(
          onTap: onTap,
          selected: selected,
          flat: true,
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected
                      ? NytoColors.surfaceElevated
                      : NytoColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: selected ? NytoColors.cta : NytoColors.headline,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: NytoText.headline.copyWith(
                        fontSize: 16,
                        color:
                            selected ? NytoColors.ctaDeep : NytoColors.headline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(hint, style: NytoText.footnote),
                  ],
                ),
              ),
              const SizedBox(width: NytoSpace.sm),
              _CheckDot(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckDot extends StatelessWidget {
  const _CheckDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? NytoColors.cta : Colors.transparent,
        border: Border.all(
          color: selected ? NytoColors.cta : NytoColors.borderStrong,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
          : null,
    );
  }
}
