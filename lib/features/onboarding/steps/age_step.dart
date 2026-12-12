import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/age_reveal.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Date of birth with the 18+ gate, then the age reveal.
class AgeStep extends StatefulWidget {
  const AgeStep({super.key, required this.data, required this.onContinue});

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<AgeStep> createState() => _AgeStepState();
}

class _AgeStepState extends State<AgeStep> {
  static const _minAge = 18;
  static const _maxAge = 100;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  DateTime? _dob;
  String? _error;

  @override
  void initState() {
    super.initState();
    final raw = widget.data.dateOfBirth;
    if (raw != null && raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) _dob = parsed;
    }
  }

  int? get _age {
    final dob = _dob;
    if (dob == null) return null;
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }

  bool get _ok {
    final age = _age;
    return age != null && age >= _minAge && age <= _maxAge;
  }

  String? get _display {
    final dob = _dob;
    if (dob == null) return null;
    return '${dob.day} ${_months[dob.month - 1]} ${dob.year}';
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final latest = DateTime(now.year - _minAge, now.month, now.day);
    final earliest = DateTime(now.year - _maxAge, now.month, now.day);
    var initial = _dob ?? DateTime(now.year - 25, 1, 1);
    if (initial.isAfter(latest)) initial = latest;
    if (initial.isBefore(earliest)) initial = earliest;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earliest,
      lastDate: latest,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Date of birth',
      confirmText: 'Done',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: DsColors.ink, onPrimary: Colors.white, surface: DsColors.card, onSurface: DsColors.ink),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: DsColors.terracotta, textStyle: DsText.button),
            ),
            datePickerTheme: DatePickerThemeData(
              backgroundColor: DsColors.card,
              headerBackgroundColor: DsColors.cream,
              headerForegroundColor: DsColors.ink,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DsRadius.lg)),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dob = picked;
      _error = null;
    });
  }

  void _go() {
    final age = _age;
    if (!_ok || _dob == null) {
      setState(() {
        _error = age != null && age < _minAge ? 'NYTO is for people 18 and over.' : 'Choose your date of birth to continue.';
      });
      return;
    }
    final d = _dob!;
    widget.data.dateOfBirth =
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    final age = _age;
    final showReveal = _ok && age != null;
    final display = _display;

    return OnboardingScaffold(
      step: 8,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(label: 'Continue', enabled: _ok, onPressed: _ok ? _go : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OnboardingTitle(
            'When’s your birthday?',
            subtitle: 'You must be 18+ to join NYTO. We match plans with people in a similar life stage.',
          ),
          const SizedBox(height: NytoSpace.xl),
          NytoReveal(
            index: 2,
            child: Semantics(
              button: true,
              label: display == null ? 'Choose date of birth' : 'Date of birth, $display. Tap to change',
              excludeSemantics: true,
              onTap: _pick,
              child: NytoPressable(
                onTap: _pick,
                scale: 0.98,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                  decoration: BoxDecoration(
                    color: DsColors.card,
                    borderRadius: BorderRadius.circular(DsRadius.md),
                    border: Border.all(color: display != null ? DsColors.ink : DsColors.border, width: display != null ? 2 : 1),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Date of birth', style: DsText.caption.copyWith(color: display != null ? DsColors.ink : DsColors.muted)),
                            const SizedBox(height: 4),
                            Text(
                              display ?? 'Choose a date',
                              style: DsText.headline.copyWith(fontSize: 18, color: display != null ? DsColors.ink : DsColors.faint),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: display != null ? DsColors.ink : DsColors.cream,
                          borderRadius: BorderRadius.circular(DsRadius.xs),
                        ),
                        child: Icon(LucideIcons.calendarDays, size: 18, color: display != null ? Colors.white : DsColors.ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_error != null) ...[const SizedBox(height: NytoSpace.sm), NytoErrorBanner(message: _error!)],
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: showReveal
                  ? KeyedSubtree(
                      key: const ValueKey('reveal'),
                      child: AgeReveal(age: age),
                    )
                  : const SizedBox.expand(key: ValueKey('empty')),
            ),
          ),
        ],
      ),
    );
  }
}
