import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/onboarding/interest_bubbles.dart';
import 'package:nyto_app/features/onboarding/models/bubble_carousel_item.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/bubble_carousel.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Step 3 — "What are you into?"
///
/// The six Explore categories float as bubbles; swipe one to the centre and
/// its interests appear underneath as chips in that category's colour. A
/// bubble wears a check once anything inside it is picked, so the carousel
/// doubles as a summary of what's been chosen.
class InterestsStep extends StatefulWidget {
  const InterestsStep({super.key, required this.data, required this.onContinue, this.step = 3});

  final OnboardingData data;
  final VoidCallback onContinue;
  final int step;

  @override
  State<InterestsStep> createState() => _InterestsStepState();
}

class _InterestsStepState extends State<InterestsStep> {
  static const _viewportFraction = 0.36;

  late final PageController _pages = PageController(viewportFraction: _viewportFraction);
  late final List<BubbleCarouselItem> _items = [for (final b in interestBubbles) b.item];
  int _focused = 0;

  Set<String> get _picked => widget.data.interests;

  /// Bubbles with at least one interest picked inside them.
  Set<String> get _bubblesWithPicks => {
    for (final b in interestBubbles)
      if (b.interestIds.any(_picked.contains)) b.id,
  };

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    if (_picked.contains(id)) {
      HapticFeedback.selectionClick();
      setState(() => _picked.remove(id));
      return;
    }
    if (_picked.length >= OnboardingData.maxInterests) {
      HapticFeedback.mediumImpact();
      showDsToast(context, '${OnboardingData.maxInterests} is plenty for now. Tap one to swap it out.');
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _picked.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final count = _picked.length;
    final bubble = interestBubbles[_focused.clamp(0, interestBubbles.length - 1)];

    return OnboardingScaffold(
      step: widget.step,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: count == 0 ? 'Pick at least one' : 'Continue ($count selected)',
        enabled: count > 0,
        onPressed: count > 0 ? widget.onContinue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OnboardingTitle('What are you into?', subtitle: 'We’ll curate plans and communities that match your vibe.'),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                // Copy + chips need ~250px; the carousel takes what's left so
                // short phones never overflow.
                final carouselH = (box.maxHeight - 330).clamp(120.0, 200.0);
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NytoReveal(
                          index: 2,
                          child: BubbleCarousel(
                            items: _items,
                            height: carouselH,
                            selectedIds: _bubblesWithPicks,
                            pageController: _pages,
                            onFocusedIndexChanged: (i) => setState(() => _focused = i),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const BubbleCarouselHint(label: 'Swipe through, then tap what you love'),
                        const SizedBox(height: 12),
                        BubbleFocusCopySynced(items: _items, pageController: _pages, height: 74),
                        const SizedBox(height: 10),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(a),
                              child: child,
                            ),
                          ),
                          child: _InterestChips(key: ValueKey(bubble.id), bubble: bubble, picked: _picked, onToggle: _toggle),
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
}

class _InterestChips extends StatelessWidget {
  const _InterestChips({super.key, required this.bubble, required this.picked, required this.onToggle});

  final InterestBubble bubble;
  final Set<String> picked;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final id in bubble.interestIds)
          if (interestById(id) case final info?)
            _Chip(
              label: info.label,
              emoji: info.emoji,
              color: bubble.category.color,
              selected: picked.contains(id),
              onTap: () => onToggle(id),
            ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.emoji, required this.color, required this.selected, required this.onTap});

  final String label;
  final String emoji;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.95,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? color : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            border: Border.all(color: selected ? color : DsColors.border),
            boxShadow: selected ? DsShadow.glow(color) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Text(label, style: DsText.labelSm.c(selected ? Colors.white : DsColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}
