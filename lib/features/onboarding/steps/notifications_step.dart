import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Step 10 — "Never miss a plan." Shows what an update looks like before
/// asking, then hands off to Home either way.
class NotificationsStep extends StatefulWidget {
  const NotificationsStep({super.key, required this.data, required this.onFinish});

  final OnboardingData data;
  final VoidCallback onFinish;

  @override
  State<NotificationsStep> createState() => _NotificationsStepState();
}

class _NotificationsStepState extends State<NotificationsStep> {
  /// Which choice is finishing — the profile sync can take a moment, and a
  /// second tap must not push Home twice.
  bool? _finishingWith;

  void _finish(bool enabled) {
    if (_finishingWith != null) return;
    setState(() => _finishingWith = enabled);
    widget.data.notificationsEnabled = enabled;
    widget.onFinish();
  }

  static List<({IconData icon, Color color, Color soft, String title, String body})> get _reasons =>
      <({IconData icon, Color color, Color soft, String title, String body})>[
        (
          icon: LucideIcons.ticket,
          color: DsColors.terracotta,
          soft: DsColors.terracottaSoft,
          title: 'Spot & ticket confirmations',
          body: 'Know the moment your spot, pass or crew link is claimed.',
        ),
        (
          icon: LucideIcons.messageSquare,
          color: DsColors.violet,
          soft: DsColors.violetSoft,
          title: 'Group chat & match reveals',
          body: 'Hear when your group unlocks so you can break the ice.',
        ),
        (
          icon: LucideIcons.zap,
          color: DsColors.amberDeep,
          soft: DsColors.amberSoft,
          title: 'Last-minute drops & reminders',
          body: 'Same-day plans near you, and your entry code before you go.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final busy = _finishingWith != null;

    return OnboardingScaffold(
      step: 10,
      totalSteps: OnboardingData.totalSteps,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DsButton(
            'Enable notifications',
            style: DsButtonStyle.brand,
            expand: true,
            icon: LucideIcons.bellRing,
            loading: _finishingWith == true,
            onTap: busy ? null : () => _finish(true),
          ),
          const SizedBox(height: 4),
          IgnorePointer(
            ignoring: busy,
            child: NytoGhostButton(label: 'Maybe later', onPressed: () => _finish(false)),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const OnboardingTitle(
            'Never miss a plan.',
            subtitle: 'Real-time updates for your outings, match drops and group chats. Change it anytime.',
          ),
          const SizedBox(height: 22),
          const NytoReveal(
            index: 2,
            child: _Preview(
              when: 'now',
              category: DsCategory.sports,
              title: 'Your spot is locked: Premier League watch party',
              body: 'Thu · 8:30 PM. 5 others are joining you.',
            ),
          ),
          const SizedBox(height: 10),
          const NytoReveal(
            index: 3,
            child: _Preview(
              when: '24h before',
              category: DsCategory.movies,
              title: 'Group chat is live for Indie Cinema Screening',
              body: 'Meet your crew and check your pass.',
            ),
          ),
          const SizedBox(height: 26),
          for (var i = 0; i < _reasons.length; i++)
            NytoReveal(
              index: i + 4,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: _reasons[i].soft, borderRadius: BorderRadius.circular(DsRadius.xs)),
                      child: Icon(_reasons[i].icon, size: 19, color: _reasons[i].color),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_reasons[i].title, style: DsText.bodyStrong.c(DsColors.ink)),
                          const SizedBox(height: 2),
                          Text(_reasons[i].body, style: DsText.caption),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A lock-screen style card showing what one update looks like.
class _Preview extends StatelessWidget {
  const _Preview({required this.when, required this.category, required this.title, required this.body});

  final String when;
  final DsCategory category;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Example notification, $when: $title. $body',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.lg),
          border: Border.all(color: DsColors.border),
          boxShadow: DsShadow.card,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: DsGradients.brand, borderRadius: BorderRadius.circular(10)),
              child: Text('N', style: DsText.title4.c(Colors.white)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('NYTO · $when', style: DsText.micro.c(DsColors.muted)),
                      const Spacer(),
                      DsBadge.soft(category.label, color: category.soft, fg: category.text),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(title, style: DsText.bodyStrong.c(DsColors.ink)),
                  const SizedBox(height: 2),
                  Text(body, style: DsText.caption),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
