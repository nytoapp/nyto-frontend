import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// One answer to "What brings you to NYTO?". [id] is stored on the profile
/// (backend: src/lib/profileIntents.ts) so it must never change.
@immutable
class OnboardingIntent {
  const OnboardingIntent(this.id, this.title, this.description, this.icon, this.color, this.soft);

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final Color soft;
}

List<OnboardingIntent> get onboardingIntents => <OnboardingIntent>[
  OnboardingIntent(
    'discover',
    'Discover',
    'Browse curated plans happening around the city',
    LucideIcons.compass,
    DsColors.terracotta,
    DsColors.terracottaSoft,
  ),
  OnboardingIntent(
    'join',
    'Join',
    'Grab a spot at an open table or group activity',
    LucideIcons.users,
    DsColors.emeraldDeep,
    DsColors.emeraldSoft,
  ),
  OnboardingIntent(
    'host',
    'Host',
    'Put together your own outing or community meetup',
    LucideIcons.circlePlus,
    DsColors.violet,
    DsColors.violetSoft,
  ),
  OnboardingIntent(
    'spontaneous',
    'Spontaneous plans',
    'Last-minute seats and same-day hangouts',
    LucideIcons.zap,
    DsColors.amberDeep,
    DsColors.amberSoft,
  ),
];

/// Step 2 — "What brings you to NYTO?" Multi-select, at least one.
class IntentsStep extends StatefulWidget {
  const IntentsStep({super.key, required this.data, required this.onContinue, this.step = 2});

  final OnboardingData data;
  final VoidCallback onContinue;
  final int step;

  @override
  State<IntentsStep> createState() => _IntentsStepState();
}

class _IntentsStepState extends State<IntentsStep> {
  Set<String> get _picked => widget.data.intents;

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final can = _picked.isNotEmpty;
    return OnboardingScaffold(
      step: widget.step,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(label: 'Continue', enabled: can, onPressed: can ? widget.onContinue : null),
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: OnboardingTitle('What brings you to NYTO?', subtitle: 'Select everything that fits how you want to show up.'),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 22)),
          SliverList.separated(
            itemCount: onboardingIntents.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final intent = onboardingIntents[i];
              return NytoReveal(
                index: i + 2,
                child: _IntentTile(intent: intent, selected: _picked.contains(intent.id), onTap: () => _toggle(intent.id)),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }
}

class _IntentTile extends StatelessWidget {
  const _IntentTile({required this.intent, required this.selected, required this.onTap});

  final OnboardingIntent intent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${intent.title}. ${intent.description}',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.98,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: selected ? DsColors.ink : DsColors.border, width: selected ? 2 : 1),
            boxShadow: selected ? DsShadow.card : null,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: intent.soft, borderRadius: BorderRadius.circular(DsRadius.sm)),
                child: Icon(intent.icon, size: 22, color: intent.color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(intent.title, style: DsText.headline.c(DsColors.ink)),
                    const SizedBox(height: 3),
                    Text(intent.description, style: DsText.caption),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              DsSelectDot(selected: selected, color: DsColors.ink, check: true),
            ],
          ),
        ),
      ),
    );
  }
}
