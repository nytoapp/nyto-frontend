import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Interests as grouped chips, up to [OnboardingData.maxInterests].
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
    'tea_coffee': Icons.coffee_rounded,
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
    'languages': Icons.translate_rounded,
    'board_games': Icons.casino_outlined,
  };

  static const _max = OnboardingData.maxInterests;

  void _toggle(String id) {
    final interests = widget.data.interests;
    if (interests.contains(id)) {
      setState(() => interests.remove(id));
      return;
    }
    if (interests.length >= _max) {
      HapticFeedback.lightImpact();
      showNytoToast(context, 'Five is the limit. Tap one to swap it out.');
      return;
    }
    setState(() => interests.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.data.interests.length;
    final can = count > 0;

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
            subtitle: 'Pick up to five. We use these to find your people.',
          ),
          const SizedBox(height: NytoSpace.md),
          NytoReveal(
            index: 2,
            child: Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: NytoTag(
                  '$count of $_max chosen',
                  key: ValueKey(count),
                  tone: count > 0 ? NytoTagTone.accent : NytoTagTone.neutral,
                  icon: count >= _max ? Icons.check_rounded : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: NytoSpace.xs),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(
                top: NytoSpace.sm,
                bottom: NytoSpace.xl,
              ),
              itemCount: OnboardingOptions.interestGroups.length,
              itemBuilder: (context, g) {
                final group = OnboardingOptions.interestGroups[g];
                return NytoReveal(
                  index: g + 3,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: NytoSpace.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            group.label.toUpperCase(),
                            style: NytoText.eyebrow,
                          ),
                        ),
                        const SizedBox(height: NytoSpace.sm),
                        Wrap(
                          spacing: NytoSpace.xs,
                          runSpacing: NytoSpace.xs,
                          children: [
                            for (final item in group.items)
                              _dim(
                                dimmed: count >= _max &&
                                    !widget.data.interests.contains(item.id),
                                child: NytoChip(
                                  label: item.label,
                                  icon: widget.data.interests.contains(item.id)
                                      ? Icons.check_rounded
                                      : _icons[item.id] ??
                                          Icons.auto_awesome_outlined,
                                  selected:
                                      widget.data.interests.contains(item.id),
                                  onTap: () => _toggle(item.id),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _dim({required bool dimmed, required Widget child}) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: dimmed ? 0.5 : 1,
      child: child,
    );
  }
}
