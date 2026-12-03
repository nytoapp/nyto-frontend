import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

/// App language. English only at launch; planned languages are listed so the
/// roadmap is visible, but they can't be chosen yet. Pops with `English`.
class LanguageSettingsScreen extends StatefulWidget {
  const LanguageSettingsScreen({super.key, required this.selected});

  final String selected;

  @override
  State<LanguageSettingsScreen> createState() => _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<LanguageSettingsScreen> {
  static const _english = 'English';

  /// Native name + English name. Only English is live.
  static const _langs = <({String name, String english, bool available})>[
    (name: 'English', english: 'English', available: true),
    (name: 'हिन्दी', english: 'Hindi', available: false),
    (name: 'తెలుగు', english: 'Telugu', available: false),
    (name: 'தமிழ்', english: 'Tamil', available: false),
    (name: 'Español', english: 'Spanish', available: false),
    (name: 'Français', english: 'French', available: false),
  ];

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: 'App language',
      footer: SettingsPrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.pop(context, _english),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.xs,
          NytoSpace.gutter,
          NytoSpace.xl,
        ),
        children: [
          const SettingsIntro(
            title: 'How should NYTO speak?',
            body: 'English for now. More languages are on the way.',
          ),
          SettingsGlassGroup(
            dividerIndent: 18,
            children: [
              for (final l in _langs)
                SettingsChoiceRow(
                  label: l.name,
                  subtitle: l.name == l.english ? null : l.english,
                  selected: l.available,
                  available: l.available,
                  // Planned languages are read-only; the "Soon" tag says why.
                  onTap: l.available
                      ? () => Navigator.pop(context, _english)
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
