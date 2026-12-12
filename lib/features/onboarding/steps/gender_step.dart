import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Single tap — picks and moves on.
class GenderStep extends StatefulWidget {
  const GenderStep({super.key, required this.data, required this.onSelected, this.allowBack = true});

  final OnboardingData data;
  final VoidCallback onSelected;

  /// False when this is the post-auth stack root (no auth history behind it).
  final bool allowBack;

  @override
  State<GenderStep> createState() => _GenderStepState();
}

class _GenderStepState extends State<GenderStep> {
  bool _navigating = false;

  Future<void> _pick(String id) async {
    // One in-flight transition only — blocks duplicate pushes / auth loops.
    if (_navigating) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    HapticFeedback.selectionClick();
    setState(() {
      widget.data.gender = id;
      _navigating = true;
    });

    // Long enough to see the selection land, short enough to feel instant.
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;

    // Still the top route? Then advance exactly once.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) {
      setState(() => _navigating = false);
      return;
    }

    widget.onSelected();
    // Stay locked until this route is covered or becomes current again after pop.
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (isCurrent && _navigating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          setState(() => _navigating = false);
        }
      });
    }

    return OnboardingScaffold(
      step: 6,
      totalSteps: OnboardingData.totalSteps,
      showBack: widget.allowBack,
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          const OnboardingTitle(
            'How do you identify?',
            subtitle: 'Helps keep every plan and table balanced, and unlocks women-led spaces.',
          ),
          const SizedBox(height: 28),
          for (var i = 0; i < OnboardingOptions.genders.length; i++)
            NytoReveal(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _GenderTile(
                  label: OnboardingOptions.genders[i].label,
                  selected: widget.data.gender == OnboardingOptions.genders[i].id,
                  enabled: !_navigating,
                  onTap: () => _pick(OnboardingOptions.genders[i].id),
                ),
              ),
            ),
          const SizedBox(height: NytoSpace.xs),
          NytoReveal(index: 6, child: Text('Tap one and we’ll move on.', style: DsText.caption)),
        ],
      ),
    );
  }
}

class _GenderTile extends StatelessWidget {
  const _GenderTile({required this.label, required this.selected, required this.enabled, required this.onTap});

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: NytoPressable(
        onTap: enabled ? onTap : null,
        scale: 0.98,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: selected ? DsColors.ink : DsColors.border, width: selected ? 2 : 1),
            boxShadow: selected ? DsShadow.card : null,
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: DsText.headline.c(DsColors.ink))),
              _Radio(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? DsColors.ink : DsColors.borderStrong, width: selected ? 6.5 : 1.5),
        color: DsColors.card,
      ),
    );
  }
}
