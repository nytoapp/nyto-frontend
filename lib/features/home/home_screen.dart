import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/chats_tab.dart';
import 'package:nyto_app/features/explore/explore_controller.dart';
import 'package:nyto_app/features/explore/explore_screen.dart';
import 'package:nyto_app/features/passes/passes_tab.dart';
import 'package:nyto_app/features/profile/profile_tab.dart';

/// Space the bottom navigation covers at the end of every tab's scroll view.
const double kNytoNavClearance = 112;

/// The signed-in app shell: Explore · Chats · Passes · Profile.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialTab = 0});

  /// 0 Explore · 1 Chats · 2 Passes · 3 Profile
  final int initialTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _tab = widget.initialTab.clamp(0, 3);
  final _explore = ExploreController();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _explore.dispose();
    _requestsPing.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await _explore.init();
    // Explain first, then ask: never fire the system prompt cold.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) await _maybeAskLocation();
  }

  Future<void> _maybeAskLocation() async {
    if (await LocationPrefs.hasAskedGps()) return;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        final yes = await _locationPrimer();
        await LocationPrefs.markGpsAsked();
        if (yes != true) return;
        permission = await Geolocator.requestPermission();
      } else {
        await LocationPrefs.markGpsAsked();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
      await _explore.refreshPosition();
      final pos = _explore.position;
      if (pos == null) return;
      final res = await locationsApi.nearestArea(lat: pos.latitude, lng: pos.longitude);
      final area = res['area'] as String?;
      if (area != null && area.isNotEmpty && mounted) await _explore.setArea(area);
    } catch (_) {
      // Location is optional: Explore works across the whole city without it.
    }
  }

  Future<bool?> _locationPrimer() {
    return showDsSheet<bool>(
      context,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(gradient: DsGradients.brand, shape: BoxShape.circle),
          child: const Icon(LucideIcons.navigation, color: Colors.white, size: 24),
        ),
        const SizedBox(height: 18),
        Text('See what’s near you', style: DsText.title2),
        const SizedBox(height: 8),
        Text(
          'We use your location to show travel times and the closest plans first. You can change your area any time.',
          style: DsText.callout,
        ),
        const SizedBox(height: 24),
        DsButton('Use my location', style: DsButtonStyle.brand, expand: true, onTap: () => Navigator.pop(ctx, true)),
        const SizedBox(height: 8),
        DsButton('Not now', style: DsButtonStyle.soft, expand: true, onTap: () => Navigator.pop(ctx, false)),
      ]),
    );
  }

  void _onAreaFromProfile(String area) {
    if (area.isNotEmpty) _explore.setArea(area);
  }

  /// Fires ChatsTab's Requests lane, e.g. from the Activity sheet.
  final _requestsPing = ValueNotifier<int>(0);

  void _openRequests() {
    _select(1);
    _requestsPing.value++;
  }

  void _select(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    if (i == 0) _explore.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final navHeight = _NavBar.height + MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Theme(
        data: DsTheme.of(Theme.of(context)),
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          extendBody: true,
          body: IndexedStack(
            index: _tab,
            children: [
              ExploreScreen(controller: _explore, bottomInset: navHeight, onOpenRequests: _openRequests),
              SafeArea(bottom: false, child: ChatsTab(active: _tab == 1, onExplore: () => _select(0), openRequests: _requestsPing)),
              SafeArea(bottom: false, child: PassesTab(active: _tab == 2, onExplore: () => _select(0))),
              SafeArea(
                bottom: false,
                child: ProfileTab(active: _tab == 3, onCityChanged: _onAreaFromProfile),
              ),
            ],
          ),
          bottomNavigationBar: _NavBar(index: _tab, onChanged: _select),
        ),
      ),
    );
  }
}

/// Bottom navigation: frosted bar, active tab in a brand-gradient pill.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onChanged});

  static const height = 68.0;

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = <(IconData, String)>[
    (LucideIcons.compass, 'Explore'),
    (LucideIcons.messageCircle, 'Chats'),
    (LucideIcons.ticket, 'Passes'),
    (LucideIcons.user, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xF2FFFFFF),
            border: Border(top: BorderSide(color: DsColors.border)),
          ),
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          child: SizedBox(
            height: height,
            child: Row(children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(child: _NavItem(icon: _items[i].$1, label: _items[i].$2, selected: i == index, onTap: () => onChanged(i))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: selected ? 60 : 48,
            height: 32,
            decoration: BoxDecoration(
              gradient: selected ? DsGradients.brand : null,
              borderRadius: BorderRadius.circular(DsRadius.pill),
              boxShadow: selected
                  ? [BoxShadow(color: DsColors.terracotta.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]
                  : null,
            ),
            child: Icon(icon, size: 19, color: selected ? Colors.white : DsColors.muted),
          ),
          const SizedBox(height: 4),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: DsText.micro.copyWith(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? DsColors.ink : DsColors.muted,
            ),
            child: Text(label),
          ),
        ]),
      ),
    );
  }
}
