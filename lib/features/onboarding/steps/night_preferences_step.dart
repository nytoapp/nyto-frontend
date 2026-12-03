import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/models/bubble_carousel_item.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/bubble_carousel.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Step 2 — spatial bubble picker for the kinds of evenings someone wants.
class NightPreferencesStep extends StatefulWidget {
  const NightPreferencesStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<NightPreferencesStep> createState() => _NightPreferencesStepState();
}

class _NightPreferencesStepState extends State<NightPreferencesStep> {
  static const _carouselViewportFraction = 0.36;

  late final PageController _pageController;
  late final List<BubbleCarouselItem> _items;
  int _focused = 0;

  @override
  void initState() {
    super.initState();
    _items = OnboardingOptions.nightPreferences;
    _pageController =
        PageController(viewportFraction: _carouselViewportFraction);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    setState(() {
      if (widget.data.nightPreferences.contains(id)) {
        widget.data.nightPreferences.remove(id);
      } else {
        widget.data.nightPreferences.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.data.nightPreferences.length;
    final canContinue = count > 0;
    final focusedItem = _items[_focused.clamp(0, _items.length - 1)];
    final focusedSelected =
        widget.data.nightPreferences.contains(focusedItem.id);

    return OnboardingScaffold(
      step: 2,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: canContinue ? 'Continue ($count)' : 'Continue',
        enabled: canContinue,
        onPressed: canContinue ? widget.onContinue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OnboardingTitle(
            'What’s your kind of evening?',
            subtitle: 'Pick as many as you like.',
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                // Copy + toggle need ~190px; the carousel takes the rest,
                // so small phones never overflow.
                final carouselH = (box.maxHeight - 196).clamp(150.0, 230.0);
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
                            selectedIds: widget.data.nightPreferences,
                            pageController: _pageController,
                            onToggleSelection: _toggle,
                            onFocusedIndexChanged: (i) =>
                                setState(() => _focused = i),
                          ),
                        ),
                        const SizedBox(height: NytoSpace.xs),
                        const BubbleCarouselHint(),
                        const SizedBox(height: NytoSpace.lg),
                        BubbleFocusCopySynced(
                          items: _items,
                          pageController: _pageController,
                          height: 92,
                        ),
                        const SizedBox(height: NytoSpace.xs),
                        Center(
                          child: NytoChip(
                            label: focusedSelected ? 'Added' : 'Add this',
                            icon: focusedSelected
                                ? Icons.check_rounded
                                : Icons.add_rounded,
                            selected: focusedSelected,
                            onTap: () => _toggle(focusedItem.id),
                          ),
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
