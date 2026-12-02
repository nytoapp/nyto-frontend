import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

class GoalsStep extends StatefulWidget {
  const GoalsStep({super.key, required this.data, required this.onContinue});

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<GoalsStep> createState() => _GoalsStepState();
}

class _GoalsStepState extends State<GoalsStep> {
  void _toggle(String id) {
    setState(() {
      if (widget.data.goals.contains(id)) {
        widget.data.goals.remove(id);
      } else if (widget.data.goals.length < 2) {
        HapticFeedback.selectionClick();
        widget.data.goals.add(id);
      }
    });
  }

  static ({IconData icon, Color bg, Color fg}) _styleFor(String id) {
    switch (id) {
      case 'discover':
        return (
          icon: Icons.explore_rounded,
          bg: NytoColors.ctaTint,
          fg: NytoColors.cta,
        );
      case 'meet':
        return (
          icon: Icons.auto_awesome_rounded,
          bg: const Color(0xFFFFEBF0),
          fg: const Color(0xFFE11D48),
        );
      case 'join':
        return (
          icon: Icons.groups_rounded,
          bg: const Color(0xFFE6F7F0),
          fg: NytoColors.moss,
        );
      case 'build':
        return (
          icon: Icons.workspace_premium_rounded,
          bg: const Color(0xFFFEF3C7),
          fg: NytoColors.gold,
        );
      default:
        return (
          icon: Icons.casino_rounded,
          bg: const Color(0xFFF3E8FF),
          fg: const Color(0xFF9333EA),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canContinue = widget.data.goals.isNotEmpty;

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
            'How do you want to NYTO?',
            subtitle: 'Pick up to two. You can always change this later.',
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: OnboardingOptions.goals.length,
              separatorBuilder: (_, __) => const SizedBox(height: 9),
              itemBuilder: (context, i) {
                final g = OnboardingOptions.goals[i];
                final selected = widget.data.goals.contains(g.id);
                final locked = !selected && widget.data.goals.length >= 2;
                final style = _styleFor(g.id);
                return _GoalTile(
                  label: g.label,
                  hint: g.hint,
                  icon: style.icon,
                  iconBg: style.bg,
                  iconFg: style.fg,
                  selected: selected,
                  locked: locked,
                  onTap: locked ? null : () => _toggle(g.id),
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
    required this.iconBg,
    required this.iconFg,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final String label;
  final String hint;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: locked ? 0.42 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: NytoGlass.panel(
            selected: selected,
            borderRadius: 18,
            padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selected ? NytoColors.cta : iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? Colors.white : iconFg,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: GoogleFonts.dmSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: NytoColors.headline,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        hint,
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          height: 1.35,
                          color: NytoColors.subtext,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? NytoColors.cta : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? NytoColors.cta
                          : NytoColors.borderStrong,
                      width: 1.6,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
