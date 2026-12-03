import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// "Curating your world" — a calm, honest few seconds: one slim progress
/// line and the three things we're reading, each ticking off in turn.
class CuratingStep extends StatefulWidget {
  const CuratingStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<CuratingStep> createState() => _CuratingStepState();
}

class _CuratingStepState extends State<CuratingStep>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 3000);

  late final AnimationController _progress;
  int _doneThrough = -1;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(vsync: this, duration: _duration)
      ..addListener(_onTick)
      ..addStatusListener(_onStatus)
      ..forward();
  }

  void _onTick() {
    final p = _progress.value;
    final done = p < 0.36
        ? -1
        : p < 0.68
            ? 0
            : p < 0.96
                ? 1
                : 2;
    if (done != _doneThrough) {
      HapticFeedback.selectionClick();
      setState(() => _doneThrough = done);
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    setState(() => _doneThrough = 2);
    HapticFeedback.mediumImpact();
    Future<void>.delayed(const Duration(milliseconds: 600), _advance);
  }

  void _advance() {
    if (!mounted || _advanced) return;
    _advanced = true;
    widget.onContinue();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  List<({IconData icon, String title, String detail})> get _lines {
    final data = widget.data;
    String summarise(List<String> labels, String fallback) {
      if (labels.isEmpty) return fallback;
      if (labels.length <= 2) return labels.join(' · ');
      return '${labels.take(2).join(' · ')} +${labels.length - 2}';
    }

    return [
      (
        icon: Icons.restaurant_rounded,
        title: 'Your kind of evening',
        detail: summarise(data.nightPreferenceLabels, 'Open to anything'),
      ),
      (
        icon: Icons.graphic_eq_rounded,
        title: 'Your social energy',
        detail: data.socialEnergyLabel ?? 'Somewhere in between',
      ),
      (
        icon: Icons.favorite_border_rounded,
        title: 'What you’re into',
        detail: summarise(data.interestLabels, 'A bit of everything'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final finished = _doneThrough >= 2;
    final name = widget.data.firstName.trim();
    final lines = _lines;

    return PopScope(
      canPop: false,
      child: OnboardingScaffold(
        step: 9,
        totalSteps: OnboardingData.totalSteps,
        showBack: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(flex: 2),
            NytoReveal(
              child: Text(
                'ONE MOMENT',
                textAlign: TextAlign.center,
                style: NytoText.eyebrow.copyWith(color: NytoColors.cta),
              ),
            ),
            const SizedBox(height: NytoSpace.sm),
            NytoReveal(
              index: 1,
              child: Semantics(
                liveRegion: true,
                header: true,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: Text(
                    finished
                        ? (name.isEmpty
                            ? 'Your world is ready'
                            : 'Ready for you, $name')
                        : 'Curating your world',
                    key: ValueKey(finished),
                    textAlign: TextAlign.center,
                    style: NytoText.title1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: NytoSpace.xs),
            NytoReveal(
              index: 2,
              child: Text(
                'A quick read so every table feels right.',
                textAlign: TextAlign.center,
                style: NytoText.body.copyWith(color: NytoColors.subtext),
              ),
            ),
            const SizedBox(height: NytoSpace.xxl),
            NytoReveal(
              index: 3,
              child: AnimatedBuilder(
                animation: _progress,
                builder: (context, _) {
                  final v = Curves.easeInOutCubic.transform(_progress.value);
                  return Semantics(
                    label: 'Progress',
                    value: '${(v * 100).round()} percent',
                    child: Row(
                      children: [
                        Expanded(
                          child: OnboardingProgressBar(progress: v),
                        ),
                        const SizedBox(width: NytoSpace.sm),
                        SizedBox(
                          width: 40,
                          child: Text(
                            '${(v * 100).round()}%',
                            textAlign: TextAlign.right,
                            style: NytoText.mono.copyWith(
                              color: NytoColors.subtext,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: NytoSpace.xl),
            NytoReveal(
              index: 4,
              child: NytoCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: NytoSpace.md,
                  vertical: NytoSpace.xs,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < lines.length; i++) ...[
                      if (i > 0) const NytoDivider(indent: 52),
                      _CurateLine(
                        icon: lines[i].icon,
                        title: lines[i].title,
                        detail: lines[i].detail,
                        done: i <= _doneThrough,
                        active: i == _doneThrough + 1,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Spacer(flex: 3),
          ],
        ),
      ),
    );
  }
}

class _CurateLine extends StatelessWidget {
  const _CurateLine({
    required this.icon,
    required this.title,
    required this.detail,
    required this.done,
    required this.active,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final lit = done || active;
    return Semantics(
      label: '$title: $detail. ${done ? 'Done' : 'In progress'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: done ? NytoColors.cta : NytoColors.surfaceSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  done ? Icons.check_rounded : icon,
                  key: ValueKey(done),
                  size: 18,
                  color: done
                      ? Colors.white
                      : (active ? NytoColors.headline : NytoColors.muted),
                ),
              ),
            ),
            const SizedBox(width: NytoSpace.md),
            Expanded(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 240),
                opacity: lit ? 1 : 0.55,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: NytoText.bodyStrong),
                    const SizedBox(height: 1),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.footnote,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
