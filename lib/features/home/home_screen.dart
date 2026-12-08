import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/chat/chat_list_tab.dart';
import 'package:nyto_app/features/home/home_header.dart';
import 'package:nyto_app/features/home/home_lanes.dart';
import 'package:nyto_app/features/home/home_table_cards.dart';
import 'package:nyto_app/features/home/home_table_filters.dart';
import 'package:nyto_app/features/meetups/meetups_lane_tab.dart';
import 'package:nyto_app/features/profile/my_bookings_screen.dart';
import 'package:nyto_app/features/profile/profile_screen.dart';
import 'package:nyto_app/features/settings/area_settings_screen.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';
import 'package:nyto_app/features/table/table_detail_screen.dart';

enum _HomeProductLane { tables, meetups }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialTab = 0});

  /// 0 Home · 1 Chats · 2 Bookings · 3 Profile
  final int initialTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _tab;
  _HomeProductLane _productLane = _HomeProductLane.tables;
  List<UpcomingTable> _tables = const [];
  bool _loading = true;
  String? _loadError;
  String _city = LocationPrefs.launchCity;
  String _area = LocationPrefs.allAreas;
  DateTime? _nextBookingOpensAt;
  HomeTableFilters _filters = const HomeTableFilters();

  Widget _productSwitch() {
    return NytoSegmented(
      segments: const [
        NytoSegment('Tables', icon: Icons.restaurant_rounded),
        NytoSegment('Meetups', icon: Icons.groups_rounded),
      ],
      index: _productLane.index,
      onChanged: (i) =>
          setState(() => _productLane = _HomeProductLane.values[i]),
    );
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
    _boot();
  }

  Future<void> _boot() async {
    final city = await LocationPrefs.loadCity();
    final area = await LocationPrefs.loadArea();
    if (!mounted) return;
    setState(() {
      _city = city;
      _area = area;
    });
    await _load();
    // Explain first, then ask: never fire the system prompt cold.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) await _maybeAskGps();
  }

  Future<void> _maybeAskGps() async {
    if (await LocationPrefs.hasAskedGps()) return;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        final yes = await _locationPrimer();
        await LocationPrefs.markGpsAsked();
        if (yes != true) return;
      } else {
        await LocationPrefs.markGpsAsked();
      }
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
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
      final area = res['area'] as String?;
      if (area == null || area.isEmpty || !mounted) return;
      await LocationPrefs.saveArea(area);
      setState(() => _area = area);
      await _load();
    } catch (_) {
      // Keep All areas — GPS is optional.
    }
  }

  Future<bool?> _locationPrimer() {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: NytoColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NytoRadius.sheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.xl,
            NytoSpace.xl,
            NytoSpace.xl,
            NytoSpace.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: NytoColors.ctaTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.near_me_rounded,
                  color: NytoColors.cta,
                  size: 24,
                ),
              ),
              const SizedBox(height: NytoSpace.lg),
              Text('See what’s near you', style: NytoText.title2),
              const SizedBox(height: NytoSpace.xs),
              Text(
                'We use your location once to pick your area, so the closest tables and meetups show first. You can change it any time.',
                style: NytoText.callout,
              ),
              const SizedBox(height: NytoSpace.xl),
              NytoButton(
                label: 'Use my location',
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
              const SizedBox(height: NytoSpace.xs),
              NytoButton.secondary(
                label: 'Not now',
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _load() async {
    final showSkeleton = _tables.isEmpty;
    if (showSkeleton && mounted) setState(() => _loading = true);

    try {
      final json = await tablesApi
          .listRaw(
            filter: 'this_week',
            city: _city,
            area: _area,
            priceMin: _filters.priceMin,
            priceMax: _filters.priceMax,
            day: _filters.day,
            tableType: _filters.tableType,
            paymentType: _filters.paymentType,
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      final rows = json['tables'];
      var parsed = rows is List
          ? rows
              .whereType<Map<String, dynamic>>()
              .map(UpcomingTable.fromJson)
              .toList()
          : <UpcomingTable>[];
      if (_filters.dayLabel == 'This weekend') {
        parsed = parsed
            .where((t) {
              final w = t.weekday.toLowerCase();
              return w.startsWith('sat') || w.startsWith('sun');
            })
            .toList();
      } else if (_filters.dayLabel == 'Next 2-3 days') {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        parsed = parsed.where((t) {
          final start = t.startsAt;
          if (start == null) return false;
          final day = DateTime(start.year, start.month, start.day);
          final diff = day.difference(today).inDays;
          return diff >= 1 && diff <= 3;
        }).toList();
      }
      DateTime? nextOpens;
      final rawNext = json['nextBookingOpensAt'];
      if (rawNext is String) {
        nextOpens = DateTime.tryParse(rawNext)?.toLocal();
      }
      setState(() {
        _tables = parsed;
        _nextBookingOpensAt = nextOpens;
        _loading = false;
        _loadError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (showSkeleton) _tables = const [];
        _loading = false;
        _loadError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (showSkeleton) _tables = const [];
        _loading = false;
        _loadError = "We couldn’t reach NYTO. Check your connection and try again.";
      });
    }
  }

  Future<void> _changeArea() async {
    final next = await openSettingsPage<String>(
      context,
      AreaSettingsScreen(selectedArea: _area),
    );
    if (next == null || !mounted) return;
    if (next == _area) return;
    await LocationPrefs.saveArea(next);
    if (!mounted) return;
    setState(() => _area = next);
    await _load();
  }

  void _onLocationFromProfile(String area) {
    if (area.isEmpty || area == _area) return;
    setState(() => _area = area);
    _load();
  }

  Future<void> _openTable(UpcomingTable table) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableDetailScreen(table: table),
      ),
    );
    if (mounted) await _load();
  }


  @override
  Widget build(BuildContext context) {
    final locationLabel = LocationPrefs.headerLabel(_area);
    final header = HomeHeader(
      locationLabel: locationLabel,
      onChangeLocation: _changeArea,
      productSwitch: _productSwitch(),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        extendBody: true,
        body: Stack(
          children: [
            const NytoAmbientField(intense: true),
            SafeArea(
              bottom: false,
              child: IndexedStack(
                index: _tab,
                children: [
                  _productLane == _HomeProductLane.meetups
                      ? MeetupsLaneTab(header: header)
                      : _HomeDiscoverTab(
                          loading: _loading,
                          error: _loadError,
                          locationLabel: locationLabel,
                          nextBookingOpensAt: _nextBookingOpensAt,
                          lanes: HomeLanes.from(_tables),
                          filters: _filters,
                          onFiltersChanged: (next) {
                            setState(() => _filters = next);
                            _load();
                          },
                          onOpen: _openTable,
                          onRefresh: _load,
                          onChangeLocation: _changeArea,
                          header: header,
                        ),
                  ChatListTab(active: _tab == 1),
                  MyBookingsScreen(
                    embedded: true,
                    active: _tab == 2,
                    onFindTable: () => setState(() => _tab = 0),
                  ),
                  ProfileScreen(
                    key: ValueKey(_area),
                    onCityChanged: _onLocationFromProfile,
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _NytoBottomNav(
          index: _tab,
          onChanged: (i) {
            final returningHome = i == 0 && _tab != 0;
            setState(() => _tab = i);
            if (returningHome) _load();
          },
        ),
      ),
    );
  }
}

/// Space the floating nav covers at the bottom of every tab's scroll view.
const double kNytoNavClearance = 112;

class _HomeDiscoverTab extends StatelessWidget {
  const _HomeDiscoverTab({
    required this.loading,
    required this.error,
    required this.locationLabel,
    required this.nextBookingOpensAt,
    required this.lanes,
    required this.filters,
    required this.onFiltersChanged,
    required this.onOpen,
    required this.onRefresh,
    required this.onChangeLocation,
    required this.header,
  });

  final bool loading;
  final String? error;
  final String locationLabel;
  final DateTime? nextBookingOpensAt;
  final HomeLanes lanes;
  final HomeTableFilters filters;
  final ValueChanged<HomeTableFilters> onFiltersChanged;
  final ValueChanged<UpcomingTable> onOpen;
  final Future<void> Function() onRefresh;
  final VoidCallback onChangeLocation;
  final Widget header;

  static const _pad = EdgeInsets.symmetric(horizontal: NytoSpace.gutter);

  @override
  Widget build(BuildContext context) {
    final open = lanes.open;
    final featured = open.isNotEmpty ? open.first : null;
    final rest = open.length > 1 ? open.sublist(1) : const <UpcomingTable>[];

    return RefreshIndicator(
      color: NytoColors.cta,
      backgroundColor: NytoColors.surfaceElevated,
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(child: header),
          const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.md)),
          SliverToBoxAdapter(
            child: HomeTableFiltersBar(
              filters: filters,
              onChanged: onFiltersChanged,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.xl)),
          if (loading)
            const SliverToBoxAdapter(
              child: Padding(padding: _pad, child: HomeTablesSkeleton()),
            )
          else if (lanes.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: kNytoNavClearance),
                child: Center(child: _emptyOrError()),
              ),
            )
          else ...[
            if (lanes.instant.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: _pad,
                  child: NytoSectionHeader(
                    leading: Icons.bolt_rounded,
                    title: 'Instant',
                    subtitle: 'Seats you can still book right now.',
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.sm)),
              SliverToBoxAdapter(
                child: _Rail(
                  height: 214,
                  itemCount: lanes.instant.length,
                  builder: (i) => InstantTableCard(
                    table: lanes.instant[i],
                    onTap: () => onOpen(lanes.instant[i]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: NytoSpace.section),
              ),
            ],
            if (featured != null) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: _pad,
                  child: NytoSectionHeader(
                    title: 'Open tables',
                    subtitle: open.length == 1
                        ? '1 table taking bookings'
                        : '${open.length} tables taking bookings',
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.sm)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: _pad,
                  child: NytoReveal(
                    child: FeaturedTableCard(
                      table: featured,
                      onTap: () => onOpen(featured),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.sm)),
              SliverPadding(
                padding: _pad,
                sliver: SliverList.separated(
                  itemCount: rest.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: NytoSpace.sm),
                  itemBuilder: (context, i) => NytoReveal(
                    index: i + 1,
                    child: OpenTableCard(
                      table: rest[i],
                      onTap: () => onOpen(rest[i]),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: NytoSpace.section),
              ),
            ],
            if (lanes.comingUp.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: _pad,
                  child: NytoSectionHeader(
                    title: 'Coming up',
                    subtitle: 'Locked for now. Each card shows when it opens.',
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.sm)),
              SliverToBoxAdapter(
                child: _Rail(
                  height: 176,
                  itemCount: lanes.comingUp.length,
                  builder: (i) => ComingUpTableCard(
                    table: lanes.comingUp[i],
                    onTap: () => onOpen(lanes.comingUp[i]),
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(
              child: SizedBox(height: kNytoNavClearance),
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyOrError() {
    if (error != null) {
      return NytoEmptyState(
        icon: Icons.wifi_off_rounded,
        title: 'Couldn’t load tables',
        message: error!,
        actionLabel: 'Try again',
        onAction: onRefresh,
      );
    }
    if (filters.hasActiveFilters) {
      return NytoEmptyState(
        icon: Icons.tune_rounded,
        title: 'No tables match',
        message: 'Filters stack together. Loosen one to see more seats.',
        actionLabel: 'Clear filters',
        onAction: () => onFiltersChanged(const HomeTableFilters()),
      );
    }
    final countdown = _countdown(nextBookingOpensAt);
    return NytoEmptyState(
      icon: Icons.event_seat_outlined,
      title: 'No tables in $locationLabel yet',
      message: countdown == null
          ? 'Try a nearby area, or pull down to refresh.'
          : 'The next booking window opens in $countdown.',
      actionLabel: 'Change area',
      onAction: onChangeLocation,
      secondaryLabel: 'Refresh',
      onSecondary: onRefresh,
    );
  }

  static String? _countdown(DateTime? opens) {
    if (opens == null) return null;
    final left = opens.difference(DateTime.now());
    if (left.isNegative) return null;
    final d = left.inDays;
    final h = left.inHours % 24;
    final m = left.inMinutes % 60;
    if (d > 0) return '${d}d ${h}h';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

/// Horizontal card rail with gutter-aligned edges.
class _Rail extends StatelessWidget {
  const _Rail({
    required this.height,
    required this.itemCount,
    required this.builder,
  });

  final double height;
  final int itemCount;
  final Widget Function(int i) builder;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(width: NytoSpace.sm),
        // Cards size to their content instead of stretching to the rail.
        itemBuilder: (_, i) => Align(
          alignment: Alignment.topLeft,
          child: builder(i),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Floating pill nav — Home, Chats, Bookings, Profile
// ═══════════════════════════════════════════════════════════════════════════

class _NytoBottomNav extends StatelessWidget {
  const _NytoBottomNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = <(IconData, IconData, String)>[
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats'),
    (
      Icons.confirmation_number_outlined,
      Icons.confirmation_number_rounded,
      'Bookings',
    ),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: NytoColors.surfaceElevated,
            borderRadius: BorderRadius.circular(NytoRadius.pill),
            border: Border.all(color: NytoColors.border),
            boxShadow: NytoShadow.float,
          ),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                _NavItem(
                  icon: index == i ? _items[i].$2 : _items[i].$1,
                  label: _items[i].$3,
                  selected: index == i,
                  onTap: () => onChanged(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: selected ? 5 : 3,
      child: Semantics(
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            height: 50,
            decoration: BoxDecoration(
              color: selected ? NytoColors.primaryCta : Colors.transparent,
              borderRadius: BorderRadius.circular(NytoRadius.pill),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? Colors.white : NytoColors.subtext,
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: NytoText.label.copyWith(
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
