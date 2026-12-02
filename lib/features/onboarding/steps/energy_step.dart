import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Social energy picker — editorial vibe cards (replaces flat smiley slider).
class EnergyStep extends StatefulWidget {
  const EnergyStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<EnergyStep> createState() => _EnergyStepState();
}

class _EnergyStepState extends State<EnergyStep> {
  /// 0 introverted · 1 ambiverted · 2 extroverted
  int _index = 1;

  static const _meta = <({
    IconData icon,
    Color bg,
    Color fg,
    String tag,
  })>[
    (
      icon: Icons.nightlight_round,
      bg: Color(0xFFF1F1F4),
      fg: Color(0xFF3F3F46),
      tag: 'DEEP 1-ON-1S · CALM',
    ),
    (
      icon: Icons.wb_twilight_rounded,
      bg: Color(0xFFFEF3C7),
      fg: NytoColors.gold,
      tag: 'EASY FLOW · BALANCED',
    ),
    (
      icon: Icons.local_fire_department_rounded,
      bg: Color(0xFFFFEBF0),
      fg: Color(0xFFE11D48),
      tag: 'BIG SPARK · SOCIAL',
    ),
  ];

  @override
  void initState() {
    super.initState();
    final current = widget.data.socialEnergy;
    final i = OnboardingOptions.socialEnergies
        .indexWhere((e) => e.id == current);
    if (i >= 0) _index = i;
  }

  void _select(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  void _go() {
    widget.data.socialEnergy = OnboardingOptions.socialEnergies[_index].id;
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    final options = OnboardingOptions.socialEnergies;

    return OnboardingScaffold(
      step: 7,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: 'Continue',
        onPressed: _go,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OnboardingTitle(
            'What’s your social energy like?',
            subtitle: 'We balance every table so nobody feels out of place.',
          ),
          const SizedBox(height: 24),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: options.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, i) {
                final opt = options[i];
                final m = _meta[i % _meta.length];
                final selected = i == _index;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _select(i),
                    borderRadius: BorderRadius.circular(22),
                    child: NytoGlass.panel(
                      selected: selected,
                      borderRadius: 22,
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: selected ? m.fg : m.bg,
                            ),
                            child: Icon(
                              m.icon,
                              size: 25,
                              color: selected ? Colors.white : m.fg,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.tag,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                    color: m.fg,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  opt.label,
                                  style: GoogleFonts.dmSerifDisplay(
                                    fontSize: 22,
                                    color: NytoColors.headline,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  opt.hint,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 13.5,
                                    height: 1.4,
                                    color: NytoColors.subtext,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 24,
                            height: 24,
                            margin: const EdgeInsets.only(top: 2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selected
                                  ? NytoColors.cta
                                  : Colors.transparent,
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
