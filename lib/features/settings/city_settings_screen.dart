import 'package:flutter/material.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

/// City picker. NYTO is Hyderabad-only at launch, so this screen is honest
/// about it: Hyderabad is selected, other cities are listed as coming soon.
/// Pops with `Hyderabad, India`.
class CitySettingsScreen extends StatefulWidget {
  const CitySettingsScreen({super.key, required this.selectedCity});

  final String selectedCity;

  @override
  State<CitySettingsScreen> createState() => _CitySettingsScreenState();
}

class _CitySettingsScreenState extends State<CitySettingsScreen> {
  final _search = TextEditingController();

  static const _cities = <({String name, bool available})>[
    (name: 'Hyderabad', available: true),
    (name: 'Bengaluru', available: false),
    (name: 'Mumbai', available: false),
    (name: 'Delhi', available: false),
    (name: 'Chennai', available: false),
    (name: 'Pune', available: false),
    (name: 'Goa', available: false),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<({String name, bool available})> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _cities;
    return _cities.where((c) => c.name.toLowerCase().contains(q)).toList();
  }

  void _done() => Navigator.pop(context, '${LocationPrefs.launchCity}, India');

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return SettingsPageScaffold(
      title: 'City',
      footer: SettingsPrimaryButton(label: 'Done', onPressed: _done),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.xs,
          NytoSpace.gutter,
          NytoSpace.xl,
        ),
        children: [
          const SettingsIntro(
            title: 'Meet people in your city',
            body: 'NYTO is live in Hyderabad. More cities are on the way.',
          ),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            style: NytoText.body,
            decoration: InputDecoration(
              hintText: 'Search cities',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: NytoSpace.lg),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: NytoSpace.xl),
              child: NytoEmptyState(
                icon: Icons.location_city_rounded,
                title: 'Not on our list yet',
                message:
                    'NYTO starts in Hyderabad. We’ll add more cities as tables '
                    'open there.',
                secondaryLabel: 'Clear search',
                onSecondary: () => setState(_search.clear),
              ),
            )
          else
            SettingsGlassGroup(
              dividerIndent: 18,
              children: [
                for (final c in list)
                  SettingsChoiceRow(
                    label: c.name,
                    subtitle: c.available ? 'Live now' : null,
                    selected: c.available,
                    available: c.available,
                    onTap: c.available ? _done : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
