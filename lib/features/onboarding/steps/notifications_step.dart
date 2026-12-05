import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Last step — explains what updates are for before asking.
class NotificationsStep extends StatefulWidget {
  const NotificationsStep({
    super.key,
    required this.data,
    required this.onFinish,
  });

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

  static const _reasons = <({IconData icon, String title, String body})>[
    (
      icon: Icons.event_seat_rounded,
      title: 'Your seat is confirmed',
      body: 'Know the moment your table is set.',
    ),
    (
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Your table chat opens',
      body: 'Say hello before you sit down.',
    ),
    (
      icon: Icons.schedule_rounded,
      title: 'A reminder before you go',
      body: 'Time, place and who to ask for.',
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
          NytoPrimaryButton(
            label: 'Keep me posted',
            loading: _finishingWith == true,
            enabled: !busy,
            onPressed: () => _finish(true),
          ),
          const SizedBox(height: NytoSpace.xxs),
          IgnorePointer(
            ignoring: busy,
            child: NytoGhostButton(
              label: 'Not now',
              onPressed: () => _finish(false),
            ),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: NytoSpace.xl),
        children: [
          const OnboardingTitle(
            'Don’t miss your table',
            subtitle:
                'We only send what helps you show up. Mute anytime in settings.',
          ),
          const SizedBox(height: NytoSpace.xl),
          const NytoReveal(index: 2, child: _NotificationPreview()),
          const SizedBox(height: NytoSpace.xl),
          for (var i = 0; i < _reasons.length; i++)
            NytoReveal(
              index: i + 3,
              child: Padding(
                padding: const EdgeInsets.only(bottom: NytoSpace.md),
                child: Row(
                  children: [
                    NytoIconTile(icon: _reasons[i].icon, accent: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_reasons[i].title, style: NytoText.bodyStrong),
                          const SizedBox(height: 2),
                          Text(_reasons[i].body, style: NytoText.footnote),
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
class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Example notification: Your table is set. Friday, 8 PM. '
          'Five others are joining you.',
      excludeSemantics: true,
      child: NytoCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: NytoColors.primaryCta,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'N',
                style: NytoText.title3.copyWith(
                  color: NytoColors.onPrimaryCta,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('NYTO', style: NytoText.label),
                      const Spacer(),
                      Text('now', style: NytoText.caption),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('Your table is set', style: NytoText.bodyStrong),
                  Text(
                    'Friday · 8:00 PM. Five others are joining you.',
                    style: NytoText.footnote,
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
