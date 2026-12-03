import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';

typedef _Area = ({String id, String name});

/// Pick a Hyderabad area (or All areas). Pops with the area id (`ALL` or
/// the area name); the caller saves it.
class AreaSettingsScreen extends StatefulWidget {
  const AreaSettingsScreen({super.key, required this.selectedArea});

  final String selectedArea;

  @override
  State<AreaSettingsScreen> createState() => _AreaSettingsScreenState();
}

class _AreaSettingsScreenState extends State<AreaSettingsScreen> {
  late String _selected;
  final _search = TextEditingController();

  /// Launch areas — replaced by `/locations/launch` when it answers.
  List<_Area> _areas = const [
    (id: LocationPrefs.allAreas, name: 'All areas'),
    (id: 'Madhapur', name: 'Madhapur'),
    (id: 'Hitech City', name: 'Hitech City'),
    (id: 'Gachibowli', name: 'Gachibowli'),
    (id: 'Kondapur', name: 'Kondapur'),
    (id: 'Jubilee Hills', name: 'Jubilee Hills'),
    (id: 'Banjara Hills', name: 'Banjara Hills'),
    (id: 'Film Nagar', name: 'Film Nagar'),
    (id: 'Ameerpet', name: 'Ameerpet'),
  ];
  bool _loading = true;

  bool _locating = false;
  String? _locateError;

  @override
  void initState() {
    super.initState();
    _selected = widget.selectedArea.isEmpty
        ? LocationPrefs.allAreas
        : widget.selectedArea;
    _loadRemote();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadRemote() async {
    try {
      final json = await locationsApi.launch();
      final rows = json['areas'];
      if (rows is List) {
        final parsed = <_Area>[];
        for (final row in rows) {
          if (row is! Map) continue;
          final id = '${row['id'] ?? ''}';
          final name = '${row['name'] ?? id}';
          if (id.isEmpty) continue;
          parsed.add((id: id, name: name));
        }
        if (parsed.isNotEmpty && mounted) {
          setState(() {
            _areas = parsed;
            _loading = false;
          });
          return;
        }
      }
    } catch (_) {
      // The built-in launch list above is the same set; use it.
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locateError = null;
    });
    String? error;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        error = 'Location is turned off on this phone. Turn it on, or pick '
            'an area below.';
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          error = 'NYTO doesn’t have location access. Allow it in Settings, '
              'or pick an area below.';
        } else {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 8),
            ),
          );
          final res = await locationsApi.nearestArea(
            lat: pos.latitude,
            lng: pos.longitude,
          );
          final area = res['area'];
          if (area is String && area.isNotEmpty) {
            if (!mounted) return;
            setState(() {
              _selected = area;
              _search.clear();
              if (!_areas.any((a) => a.id == area)) {
                _areas = [..._areas, (id: area, name: area)];
              }
            });
            showNytoToast(context, 'Closest area: $area');
          } else {
            error = 'We couldn’t match you to an area. Pick one below.';
          }
        }
      }
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'We couldn’t get your location. Try again, or pick an area '
          'below.';
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locateError = error;
    });
  }

  List<_Area> get _filtered {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _areas;
    return _areas.where((a) => a.name.toLowerCase().contains(q)).toList();
  }

  String get _selectedName {
    for (final a in _areas) {
      if (a.id == _selected) return a.name;
    }
    return _selected;
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    final all = _selected == LocationPrefs.allAreas;

    return SettingsPageScaffold(
      title: 'Location',
      footer: SettingsPrimaryButton(
        label: all ? 'Show all of Hyderabad' : 'Show tables in $_selectedName',
        onPressed: () => Navigator.pop(context, _selected),
      ),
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
            title: 'Where in Hyderabad?',
            body: 'We show tables in your area first, then the neighbourhoods '
                'around it.',
          ),
          _LocateCard(
            locating: _locating,
            onTap: _useMyLocation,
          ),
          if (_locateError != null) ...[
            const SizedBox(height: NytoSpace.sm),
            NytoErrorBanner(
              message: _locateError!,
              onDismiss: () => setState(() => _locateError = null),
            ),
          ],
          const SizedBox(height: NytoSpace.xl),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            style: NytoText.body,
            decoration: InputDecoration(
              hintText: 'Search areas',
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
          const SizedBox(height: NytoSpace.md),
          if (_loading)
            for (var i = 0; i < 6; i++) ...[
              const NytoSkeleton(height: 58, radius: NytoRadius.input),
              const SizedBox(height: NytoSpace.xs),
            ]
          else if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: NytoSpace.xl),
              child: NytoEmptyState(
                icon: Icons.location_searching_rounded,
                title: 'No area called “${_search.text.trim()}”',
                message: 'NYTO is in a handful of Hyderabad areas for now. '
                    'Try another name, or clear the search to see them all.',
                secondaryLabel: 'Clear search',
                onSecondary: () => setState(_search.clear),
              ),
            )
          else
            for (final a in list) ...[
              _AreaTile(
                name: a.name,
                subtitle: a.id == LocationPrefs.allAreas
                    ? 'Every table in Hyderabad'
                    : null,
                selected: _selected == a.id,
                onTap: () => setState(() => _selected = a.id),
              ),
              const SizedBox(height: NytoSpace.xs),
            ],
        ],
      ),
    );
  }
}

class _LocateCard extends StatelessWidget {
  const _LocateCard({required this.locating, required this.onTap});

  final bool locating;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: locating ? 'Finding your area' : 'Use my location',
      excludeSemantics: true,
      child: NytoCard(
        flat: true,
        onTap: locating ? null : onTap,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            const NytoIconTile(
              icon: Icons.my_location_rounded,
              size: 38,
              accent: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    locating ? 'Finding your area…' : 'Use my location',
                    style: NytoText.bodyStrong.on(NytoColors.cta),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Picks the closest NYTO area to you.',
                    style: NytoText.footnote.copyWith(
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (locating)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }
}

/// Selected = ctaTint fill + 1.5px forest border + deep label + check.
class _AreaTile extends StatelessWidget {
  const _AreaTile({
    required this.name,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String name;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: [name, ?subtitle].join(', '),
      excludeSemantics: true,
      child: NytoCard(
        flat: true,
        selected: selected,
        radius: NytoRadius.input,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        name,
                        style: NytoText.bodyStrong.on(
                          selected ? NytoColors.ctaDeep : NytoColors.headline,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: NytoText.footnote.copyWith(
                            fontWeight: FontWeight.w400,
                            color: selected
                                ? NytoColors.ctaDeep
                                : NytoColors.subtext,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: settingsMotion(
                  context,
                  const Duration(milliseconds: 180),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_circle_rounded,
                        key: ValueKey('on'),
                        size: 22,
                        color: NytoColors.cta,
                      )
                    : const Icon(
                        Icons.radio_button_unchecked_rounded,
                        key: ValueKey('off'),
                        size: 22,
                        color: NytoColors.borderStrong,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
