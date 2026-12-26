import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/auth/guest_session.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/chats/chats_tab.dart';
import 'package:nyto_app/features/explore/explore_controller.dart';
import 'package:nyto_app/features/explore/explore_screen.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/home/tab_motion.dart';
import 'package:nyto_app/features/host/host_launcher.dart';
import 'package:nyto_app/features/passes/passes_tab.dart';
import 'package:nyto_app/features/profile/profile_tab.dart';

/// Space the bottom navigation covers at the end of every tab's scroll view.
const double kNytoNavClearance = 112;

/// The app shell: Explore · Chats · Host · Passes · Profile.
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
    GuestSession.listenable.addListener(_onSessionChanged);
    _boot();
  }

  /// Joining personalises the feed (For you, own plans), so reload it.
  void _onSessionChanged() {
    if (mounted) _explore.refresh();
  }

  @override
  void dispose() {
    GuestSession.listenable.removeListener(_onSessionChanged);
    _explore.dispose();
    _requestsPing.dispose();
    _hosted.dispose();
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
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
        ],
      ),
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

  /// Ticks after something is hosted or posted, so Explore reloads.
  final _hosted = ValueNotifier<int>(0);

  /// The Host button steps aside while you scroll down through plans and
  /// comes back the moment you scroll up, so it never sits on a card.
  final _hostVisible = ValueNotifier<bool>(true);

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    switch (n.direction) {
      case ScrollDirection.reverse:
        _hostVisible.value = false;
      case ScrollDirection.forward:
        _hostVisible.value = true;
      case ScrollDirection.idle:
        if (n.metrics.pixels <= 0) _hostVisible.value = true;
    }
    return false;
  }

  Future<void> _host() async {
    final outcome = await HostLauncher.open(context);
    if (outcome != null && mounted) _hosted.value++;
  }

  static const _memberFaces = [JoinFace.chats, JoinFace.passes, JoinFace.profile];

  Future<void> _select(int i) async {
    if (i == _tab) return;
    // Guests browse Explore freely; the other tabs are theirs once they join.
    if (i != 0 && GuestSession.isGuest) {
      if (!await requireMember(context, face: _memberFaces[i - 1]) || !mounted) return;
    }
    setState(() => _tab = i);
    if (i == 0) _explore.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final navHeight = _NavBar.height + MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: DsSystemUi.onLight,
      child: Theme(
        data: DsTheme.of(Theme.of(context)),
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          extendBody: true,
          body: NotificationListener<UserScrollNotification>(
            onNotification: _onScroll,
            child: ValueListenableBuilder<bool>(
              valueListenable: GuestSession.listenable,
              builder: (context, signedIn, _) => FadeThroughTabs(
                index: signedIn ? _tab : 0,
                children: [
                  ExploreScreen(controller: _explore, bottomInset: navHeight, onOpenRequests: _openRequests, refreshSignal: _hosted),
                  // Member tabs are only built once there is an account to load them for.
                  if (!signedIn) ...const [SizedBox.shrink(), SizedBox.shrink(), SizedBox.shrink()] else ...[
                    SafeArea(
                      bottom: false,
                      child: ChatsTab(active: _tab == 1, onExplore: () => _select(0), openRequests: _requestsPing),
                    ),
                    SafeArea(
                      bottom: false,
                      child: PassesTab(active: _tab == 2, onExplore: () => _select(0)),
                    ),
                    SafeArea(
                      bottom: false,
                      child: ProfileTab(active: _tab == 3, onCityChanged: _onAreaFromProfile),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Host lives on Explore, where people are deciding what to do.
          floatingActionButton: ValueListenableBuilder<bool>(
            valueListenable: GuestSession.listenable,
            builder: (context, signedIn, _) => (signedIn ? _tab : 0) == 0
                ? ValueListenableBuilder<bool>(
                    valueListenable: _hostVisible,
                    builder: (context, shown, child) => AnimatedSlide(
                      offset: shown ? Offset.zero : const Offset(0, 2),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: const Duration(milliseconds: 200), child: child),
                    ),
                    child: _HostButton(onTap: _host),
                  )
                : const SizedBox.shrink(),
          ),
          bottomNavigationBar: ValueListenableBuilder<bool>(
            valueListenable: GuestSession.listenable,
            builder: (context, signedIn, _) => _NavBar(index: signedIn ? _tab : 0, onChanged: _select),
          ),
        ),
      ),
    );
  }
}

/// Bottom navigation: frosted bar with one brand pill that glides between
/// tabs, stretching as it travels, while a thin coral sweep runs along the
/// bar's top edge. Motion says "moving", so a tab change never reads as waiting.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onChanged});

  static const height = 68.0;
  static const _pillWidth = 60.0;
  static const _pillHeight = 32.0;

  /// Icon pill + gap + label, centred in the bar.
  static const _stackHeight = _pillHeight + 4 + 15;

  final int index;
  final ValueChanged<int> onChanged;

  static const _slots = 4;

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
          decoration: BoxDecoration(
            color: DsColors.card.withValues(alpha: 0.95),
            border: Border(top: BorderSide(color: DsColors.border)),
          ),
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          child: SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, box) {
                final slot = box.maxWidth / _slots;
                return TabGlideBuilder(
                  index: index,
                  builder: (context, glide) {
                    final centre = slot * (glide.position + 0.5);
                    final pillWidth = _pillWidth + 26 * glide.energy;
                    final sweepWidth = 28 + slot * 0.9 * glide.energy;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Sweep line along the top edge, only while moving.
                        Positioned(
                          top: -1,
                          left: centre - sweepWidth / 2,
                          width: sweepWidth,
                          height: 2,
                          child: Opacity(
                            opacity: glide.energy,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0x00E85D3F), DsColors.terracotta, DsColors.magenta, Color(0x00EC4899)],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // The one pill: the active tab's background.
                        Positioned(
                          top: (height - _stackHeight) / 2,
                          left: centre - pillWidth / 2,
                          width: pillWidth,
                          height: _pillHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: DsGradients.brand,
                              borderRadius: BorderRadius.circular(DsRadius.pill),
                              boxShadow: [
                                BoxShadow(
                                  color: DsColors.terracotta.withValues(alpha: 0.35),
                                  blurRadius: 12 + 6 * glide.energy,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < _items.length; i++) ...[
                              Expanded(
                                child: _NavItem(
                                  icon: _items[i].$1,
                                  label: _items[i].$2,
                                  // How much of the pill sits under this tab: 1 centred, 0 away.
                                  lit: (1 - (glide.position - i).abs()).clamp(0.0, 1.0),
                                  selected: i == index,
                                  onTap: () => onChanged(i),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.lit, required this.selected, required this.onTap});

  final IconData icon;
  final String label;

  /// 0 → 1 as the pill arrives: the icon turns white under it.
  final double lit;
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: _NavBar._pillHeight,
              child: Center(
                child: Transform.scale(
                  scale: 1 + 0.08 * lit,
                  child: Icon(icon, size: 19, color: Color.lerp(DsColors.muted, Colors.white, lit)),
                ),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 15,
              child: Text(
                label,
                style: DsText.micro.copyWith(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: Color.lerp(DsColors.muted, DsColors.ink, lit),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Host button in the middle of the bar: not a tab, a way to start
/// something. A raised brand circle so it reads as the main action.

/// "Host": one clear button on Explore for hosting anything, or posting a spare.
class _HostButton extends StatelessWidget {
  const _HostButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A round + like every modern create button; holding it says what it does.
    return Tooltip(
      message: "Host",
      preferBelow: false,
      verticalOffset: 40,
      child: Semantics(
        button: true,
        label: "Host a plan or pass on a spare",
        excludeSemantics: true,
        child: NytoPressable(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          scale: 0.9,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: DsGradients.brand,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: DsColors.terracotta.withValues(alpha: 0.42), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: const Icon(LucideIcons.plus, size: 26, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
