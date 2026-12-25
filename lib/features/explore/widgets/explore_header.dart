import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/widgets/explore_filters.dart';

/// Location pill · Notifications · Clubs (rightmost).
class ExploreTopBar extends StatelessWidget {
  const ExploreTopBar({
    super.key,
    required this.city,
    required this.area,
    required this.onLocation,
    required this.onClubs,
    required this.onNotifications,
  });

  final String city;
  final String area;
  final VoidCallback onLocation;
  final VoidCallback onClubs;
  final VoidCallback onNotifications;

  @override
  Widget build(BuildContext context) {
    final all = area == LocationPrefs.allAreas;
    // Neighbourhood first, city under it: where you are reads at a glance.
    final primary = all ? city : area;
    final secondary = all ? 'All neighbourhoods' : city;
    final label = all ? city : '$area, $city';
    return Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Semantics(
              button: true,
              label: 'Location: $label. Change',
              child: NytoPressable(
                onTap: onLocation,
                scale: 0.96,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: DsColors.terracotta.withValues(alpha: 0.14), shape: BoxShape.circle),
                      child: const Icon(LucideIcons.mapPin, size: 19, color: DsColors.terracotta),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: Text(
                                    primary,
                                    key: ValueKey(primary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: DsText.label.c(DsColors.ink).copyWith(fontSize: 16),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(LucideIcons.chevronDown, size: 17, color: DsColors.terracotta),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(secondary, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption.copyWith(fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DsIconButton(LucideIcons.bell, tooltip: 'Notifications', onTap: onNotifications),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Clubs and venues',
                child: NytoPressable(
                  onTap: onClubs,
                  scale: 0.95,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(DsRadius.pill)),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.sparkles, size: 14, color: DsColors.violet),
                        const SizedBox(width: 5),
                        Text('Clubs', style: DsText.labelSm.c(DsColors.violet)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Where are you going out? City row (Hyderabad live, others coming soon)
/// plus neighbourhoods. Returns the chosen area, or null if dismissed.
Future<String?> showLocationSheet(BuildContext context, {required String city, required String area}) {
  return showDsSheet<String>(
    context,
    title: 'Where are you going out?',
    subtitle: 'Pick a neighbourhood, or see everything in $city.',
    builder: (ctx) => _LocationSheetBody(city: city, area: area),
  );
}

class _LocationSheetBody extends StatefulWidget {
  const _LocationSheetBody({required this.city, required this.area});

  final String city;
  final String area;

  @override
  State<_LocationSheetBody> createState() => _LocationSheetBodyState();
}

class _LocationSheetBodyState extends State<_LocationSheetBody> {
  static const _soon = [('🇮🇳', 'Bengaluru'), ('🇬🇧', 'London'), ('🇺🇸', 'Atlanta'), ('🇦🇪', 'Dubai')];

  late final Future<List<String>> _areas = _loadAreas();

  Future<List<String>> _loadAreas() async {
    final res = await locationsApi.launch();
    return (res['areas'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((a) => a['kind'] == 'area')
        .map((a) => a['name'] as String)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 64,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              _CityChip(flag: '🇮🇳', city: widget.city, caption: 'India · ₹', active: true),
              for (final (flag, name) in _soon) ...[
                const SizedBox(width: 8),
                NytoPressable(
                  scale: 0.95,
                  onTap: () => showDsToast(context, 'NYTO is coming to $name soon. Hyderabad is live now.', icon: LucideIcons.planeTakeoff),
                  child: _CityChip(flag: flag, city: name, caption: 'Coming soon', active: false),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('NEIGHBOURHOODS IN ${widget.city.toUpperCase()}', style: DsText.eyebrow.c(DsColors.muted)),
        const SizedBox(height: 10),
        FutureBuilder<List<String>>(
          future: _areas,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Column(
                children: List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: DsSkeleton(height: 50, radius: DsRadius.md),
                  ),
                ),
              );
            }
            final areas = snap.data ?? const <String>[];
            return Column(
              children: [
                OptionRow(
                  label: 'All of ${widget.city}',
                  selected: widget.area == LocationPrefs.allAreas,
                  onTap: () => Navigator.pop(context, LocationPrefs.allAreas),
                ),
                for (final a in areas) OptionRow(label: a, selected: a == widget.area, onTap: () => Navigator.pop(context, a)),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CityChip extends StatelessWidget {
  const _CityChip({required this.flag, required this.city, required this.caption, required this.active});

  final String flag;
  final String city;
  final String caption;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: active ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? DsColors.ink : DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.md),
          border: Border.all(color: active ? DsColors.ink : DsColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$flag $city', style: DsText.labelSm.c(active ? DsColors.onInk : DsColors.ink)),
            const SizedBox(height: 2),
            Text(caption, style: DsText.micro.c(active ? DsColors.onInk.withValues(alpha: 0.7) : DsColors.muted)),
          ],
        ),
      ),
    );
  }
}
