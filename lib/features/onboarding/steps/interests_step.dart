import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

class InterestsStep extends StatefulWidget {
  const InterestsStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<InterestsStep> createState() => _InterestsStepState();
}

class _InterestsStepState extends State<InterestsStep> {
  static const _icons = <String, IconData>{
    'food': Icons.restaurant_rounded,
    'cooking': Icons.soup_kitchen_rounded,
    'coffee': Icons.coffee_rounded,
    'wine': Icons.wine_bar_rounded,
    'cricket': Icons.sports_cricket_rounded,
    'football': Icons.sports_soccer_rounded,
    'badminton': Icons.sports_tennis_rounded,
    'running': Icons.directions_run_rounded,
    'gym': Icons.fitness_center_rounded,
    'yoga': Icons.self_improvement_rounded,
    'film': Icons.movie_outlined,
    'music': Icons.music_note_rounded,
    'books': Icons.menu_book_rounded,
    'art': Icons.palette_outlined,
    'travel': Icons.flight_takeoff_rounded,
    'photography': Icons.camera_alt_outlined,
    'startups': Icons.rocket_launch_rounded,
    'tech': Icons.memory_rounded,
    'design': Icons.brush_outlined,
    'business': Icons.trending_up_rounded,
    'gaming': Icons.sports_esports_rounded,
    'pets': Icons.pets_rounded,
    'nature': Icons.park_outlined,
  };

  void _toggle(String id) {
    setState(() {
      if (widget.data.interests.contains(id)) {
        widget.data.interests.remove(id);
      } else if (widget.data.interests.length < OnboardingData.maxInterests) {
        HapticFeedback.selectionClick();
        widget.data.interests.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = widget.data.interests.length;
    final can = selectedCount > 0;
    final items = OnboardingOptions.interests;

    return OnboardingScaffold(
      step: 8,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: 'Continue',
        enabled: can,
        onPressed: can ? widget.onContinue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OnboardingTitle(
            'What are you into?',
            subtitle:
                'Pick up to five. Deeper matching comes when you book a table.',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: selectedCount > 0
                  ? NytoColors.ctaTint
                  : NytoColors.surfaceSoft,
            ),
            child: Text(
              '$selectedCount of ${OnboardingData.maxInterests} selected',
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selectedCount > 0 ? NytoColors.cta : NytoColors.muted,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: items.map((item) {
                  final selected = widget.data.interests.contains(item.id);
                  final locked = !selected &&
                      widget.data.interests.length >=
                          OnboardingData.maxInterests;
                  return _InterestChip(
                    label: item.label,
                    icon: _icons[item.id] ?? Icons.auto_awesome_outlined,
                    selected: selected,
                    locked: locked,
                    onTap: locked ? null : () => _toggle(item.id),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InterestChip extends StatelessWidget {
  const _InterestChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: locked ? 0.38 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: selected
                  ? NytoColors.primaryCta
                  : NytoColors.surfaceElevated,
              border: Border.all(
                color: selected ? NytoColors.primaryCta : NytoColors.border,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: NytoColors.primaryCta.withValues(alpha: 0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? Colors.white : NytoColors.subtext,
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : NytoColors.headline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
