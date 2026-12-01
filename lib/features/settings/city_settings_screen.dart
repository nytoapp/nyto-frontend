import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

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

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: 'City',
      footer: SettingsPrimaryButton(
        label: 'Done',
        onPressed: () {
          Navigator.pop(context, '${LocationPrefs.launchCity}, India');
        },
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        children: [
          Text(
            'Meet people\naround your city.',
            style: GoogleFonts.dmSerifDisplay(
              fontSize: 26,
              height: 1.15,
              color: NytoColors.cream,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'NYTO is live in Hyderabad for launch. Other cities are on the roadmap — no fake member counts.',
            style: GoogleFonts.dmSans(
              fontSize: 14,
              height: 1.4,
              color: NytoColors.cream.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.dmSans(color: NytoColors.cream, fontSize: 15),
            cursorColor: NytoColors.ctaSoft,
            decoration: InputDecoration(
              hintText: 'Your city',
              hintStyle: GoogleFonts.dmSans(
                color: NytoColors.cream.withValues(alpha: 0.35),
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                color: NytoColors.cream.withValues(alpha: 0.4),
              ),
              filled: true,
              fillColor: NytoColors.cream.withValues(alpha: 0.05),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(
                  color: NytoColors.cream.withValues(alpha: 0.12),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide:
                    const BorderSide(color: NytoColors.ctaSoft, width: 1.3),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 16),
          NytoGlass.panel(
            borderRadius: 20,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < _filtered.length; i++) ...[
                  _CityRow(
                    name: _filtered[i].name,
                    available: _filtered[i].available,
                    selected: _filtered[i].available,
                    onTap: () {
                      if (_filtered[i].available) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${_filtered[i].name} isn’t live yet — Hyderabad only for now.',
                          ),
                          backgroundColor: NytoColors.surface,
                        ),
                      );
                    },
                  ),
                  if (i < _filtered.length - 1)
                    Divider(
                      height: 1,
                      indent: 18,
                      endIndent: 18,
                      color: NytoColors.cream.withValues(alpha: 0.07),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.name,
    required this.available,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool available;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: available ? 1 : 0.55,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$name 🇮🇳',
                        style: GoogleFonts.dmSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: NytoColors.cream,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        available ? 'Live now' : 'Coming soon',
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          color: NytoColors.cream.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                ),
                _RadioDot(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected
              ? NytoColors.ctaSoft
              : NytoColors.cream.withValues(alpha: 0.28),
          width: 1.6,
        ),
      ),
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: selected ? 11 : 0,
          height: selected ? 11 : 0,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: NytoColors.cta,
          ),
        ),
      ),
    );
  }
}
