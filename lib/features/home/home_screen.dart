import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/prefs/city_prefs.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/features/chat/chat_list_tab.dart';
import 'package:nyto_app/features/home/home_lanes.dart';
import 'package:nyto_app/features/home/home_table_filters.dart';
import 'package:nyto_app/features/meetups/meetups_lane_tab.dart';
import 'package:nyto_app/features/profile/my_bookings_screen.dart';
import 'package:nyto_app/features/profile/profile_screen.dart';
import 'package:nyto_app/features/settings/area_settings_screen.dart';
import 'package:nyto_app/features/settings/settings_chrome.dart';
import 'package:nyto_app/features/table/table_detail_screen.dart';
import 'package:nyto_app/domain/table.dart';

enum _HomeProductLane { venues, meetups }

String _opensInLabel(DateTime? opensAt, [DateTime? now]) {
  final n = now ?? DateTime.now();
  if (opensAt == null) return 'Opens soon';
  if (!opensAt.isAfter(n)) return 'Open now';
  final d = opensAt.difference(n);
  if (d.inDays >= 1) {
    final hours = d.inHours % 24;
    return hours > 0 ? 'Opens in ${d.inDays}d ${hours}h' : 'Opens in ${d.inDays}d';
  }
  if (d.inHours >= 1) {
    final mins = d.inMinutes % 60;
    return mins > 0
        ? 'Opens in ${d.inHours}h ${mins}m'
        : 'Opens in ${d.inHours}h';
  }
  final mins = d.inMinutes.clamp(1, 59);
  return 'Opens in ${mins}m';
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialTab = 0});

  /// 0 Home · 1 Chat · 2 Bookings · 3 Profile
  final int initialTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _tab;
  _HomeProductLane _productLane = _HomeProductLane.venues;
  List<UpcomingTable> _tables = const [];
  bool _loading = true;
  String _city = LocationPrefs.launchCity;
  String _area = LocationPrefs.allAreas;
  DateTime? _nextBookingOpensAt;
  HomeTableFilters _filters = const HomeTableFilters();

  Widget _productSwitch() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: NytoColors.surfaceSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: NytoColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ProductLaneChip(
              label: 'Venues',
              icon: Icons.restaurant_rounded,
              selected: _productLane == _HomeProductLane.venues,
              onTap: () =>
                  setState(() => _productLane = _HomeProductLane.venues),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ProductLaneChip(
              label: 'Meetups',
              icon: Icons.groups_rounded,
              selected: _productLane == _HomeProductLane.meetups,
              onTap: () =>
                  setState(() => _productLane = _HomeProductLane.meetups),
            ),
          ),
        ],
      ),
    );
  }

  VoidCallback get _onBell => () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Notifications coming soon — booking reminders will land here.',
            ),
            backgroundColor: NytoColors.surface,
          ),
        );
      };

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
    await _maybeAskGps();
    await _load();
  }

  Future<void> _maybeAskGps() async {
    if (await LocationPrefs.hasAskedGps()) return;
    await LocationPrefs.markGpsAsked();
    try {
      var permission = await Geolocator.checkPermission();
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
    } catch (_) {
      // Keep All areas — GPS is optional.
    }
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
      });
    } on ApiException catch (_) {
      if (!mounted) return;
      setState(() {
        if (showSkeleton) _tables = const [];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (showSkeleton) _tables = const [];
        _loading = false;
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: NytoColors.ground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.brandInk,
        extendBody: false,
        body: Stack(
          children: [
            const NytoAmbientField(intense: true),
            SafeArea(
              bottom: false,
              child: IndexedStack(
                index: _tab,
                children: [
                  _productLane == _HomeProductLane.meetups
                      ? MeetupsLaneTab(
                          locationLabel: LocationPrefs.headerLabel(_area),
                          onBell: _onBell,
                          onChangeLocation: _changeArea,
                          productSwitch: _productSwitch(),
                        )
                      : _HomeDiscoverTab(
                          loading: _loading,
                          locationLabel: LocationPrefs.headerLabel(_area),
                          nextBookingOpensAt: _nextBookingOpensAt,
                          lanes: HomeLanes.from(_tables),
                          filters: _filters,
                          onFiltersChanged: (next) {
                            setState(() => _filters = next);
                            _load();
                          },
                          onOpen: _openTable,
                          onBell: _onBell,
                          onRefresh: _load,
                          onChangeLocation: _changeArea,
                          productSwitch: _productSwitch(),
                        ),
                  ChatListTab(active: _tab == 1),
                  MyBookingsScreen(embedded: true, active: _tab == 2),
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

class _ProductLaneChip extends StatelessWidget {
  const _ProductLaneChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected ? NytoColors.primaryCta : Colors.transparent,
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: NytoColors.primaryCta.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? NytoColors.onPrimaryCta : NytoColors.subtext,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.dmSans(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: selected ? NytoColors.onPrimaryCta : NytoColors.subtext,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeDiscoverTab extends StatefulWidget {
  const _HomeDiscoverTab({
    required this.loading,
    required this.locationLabel,
    required this.nextBookingOpensAt,
    required this.lanes,
    required this.filters,
    required this.onFiltersChanged,
    required this.onOpen,
    required this.onBell,
    required this.onRefresh,
    required this.onChangeLocation,
    required this.productSwitch,
  });

  final bool loading;
  final String locationLabel;
  final DateTime? nextBookingOpensAt;
  final HomeLanes lanes;
  final HomeTableFilters filters;
  final ValueChanged<HomeTableFilters> onFiltersChanged;
  final ValueChanged<UpcomingTable> onOpen;
  final VoidCallback onBell;
  final Future<void> Function() onRefresh;
  final VoidCallback onChangeLocation;
  final Widget productSwitch;

  @override
  State<_HomeDiscoverTab> createState() => _HomeDiscoverTabState();
}

class _HomeDiscoverTabState extends State<_HomeDiscoverTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  final _scroll = ScrollController();
  final _instantKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _fade = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic));
    _enter.forward();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _jumpToInstant() {
    final ctx = _instantKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  String get _city => widget.locationLabel;

  @override
  Widget build(BuildContext context) {
    final lanes = widget.lanes;
    final hasInstant = lanes.instant.isNotEmpty;

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 12, 0),
              child: Row(
                children: [
                  InkWell(
                    onTap: widget.onChangeLocation,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _city,
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: NytoColors.cream.withValues(alpha: 0.55),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.location_on_rounded,
                            size: 14,
                            color: NytoColors.ctaSoft.withValues(alpha: 0.85),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: NytoColors.cream.withValues(alpha: 0.35),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: widget.onBell,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.notifications_none_rounded,
                      size: 22,
                      color: NytoColors.cream.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
              child: Text(
                'What’s alive near you',
                style: GoogleFonts.dmSerifDisplay(
                  fontSize: 30,
                  fontWeight: FontWeight.w400,
                  height: 1.1,
                  color: NytoColors.cream,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
              child: widget.productSwitch,
            ),
            const SizedBox(height: 12),
            HomeTableFiltersBar(
              filters: widget.filters,
              onChanged: widget.onFiltersChanged,
            ),
            const SizedBox(height: 6),
            if (hasInstant && !widget.loading) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _InstantShortcut(
                    count: lanes.instant.length,
                    onTap: _jumpToInstant,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: widget.loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: NytoColors.brandPink,
                      ),
                    )
                  : lanes.isEmpty
                      ? _HomeEmptyState(
                          locationLabel: widget.locationLabel,
                          nextBookingOpensAt: widget.nextBookingOpensAt,
                          filtersActive: widget.filters.hasActiveFilters,
                          onRefresh: widget.onRefresh,
                          onChangeLocation: widget.onChangeLocation,
                        )
                      : RefreshIndicator(
                          color: NytoColors.cta,
                          backgroundColor: NytoColors.surfaceElevated,
                          onRefresh: widget.onRefresh,
                          child: ListView(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                            children: [
                              if (hasInstant) ...[
                                KeyedSubtree(
                                  key: _instantKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const _SectionLabel(
                                        eyebrow: 'INSTANT',
                                        title: 'Last seats today',
                                        subtitle:
                                            'Open seats on tables near you — book now.',
                                        accent: NytoColors.orange,
                                      ),
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 168,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: lanes.instant.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(width: 10),
                                          itemBuilder: (context, i) {
                                            final t = lanes.instant[i];
                                            return Opacity(
                                              opacity: t.bookable ? 1 : 0.55,
                                              child: _InstantRailCard(
                                                table: t,
                                                onTap: () => widget.onOpen(t),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 26),
                              ],
                              if (lanes.open.isNotEmpty) ...[
                                Row(
                                  children: [
                                    Text(
                                      'Open tables',
                                      style: GoogleFonts.dmSerifDisplay(
                                        fontSize: 21,
                                        color: NytoColors.headline,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${lanes.open.length} available',
                                      style: GoogleFonts.dmSans(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: NytoColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                for (int i = 0; i < lanes.open.length; i++) ...[
                                  Opacity(
                                    opacity: lanes.open[i].bookable ? 1 : 0.55,
                                    child: i == 0
                                        ? _FeaturedTableCard(
                                            table: lanes.open[i],
                                            onTap: () =>
                                                widget.onOpen(lanes.open[i]),
                                          )
                                        : _OpenTableRow(
                                            table: lanes.open[i],
                                            onTap: () =>
                                                widget.onOpen(lanes.open[i]),
                                          ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                const SizedBox(height: 20),
                              ],
                              if (lanes.comingUp.isNotEmpty) ...[
                                const _SectionLabel(
                                  eyebrow: 'LATER',
                                  title: 'Coming up',
                                  subtitle:
                                      'Each card shows when booking opens.',
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 156,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: lanes.comingUp.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(width: 10),
                                    itemBuilder: (context, i) {
                                      final t = lanes.comingUp[i];
                                      return _ComingUpRailCard(
                                        table: t,
                                        onTap: () => widget.onOpen(t),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.accent,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final a = accent ?? NytoColors.ctaSoft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: GoogleFonts.dmSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: a,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: GoogleFonts.dmSerifDisplay(
            fontSize: 22,
            height: 1.15,
            color: NytoColors.cream,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              height: 1.35,
              color: NytoColors.cream.withValues(alpha: 0.4),
            ),
          ),
        ],
      ],
    );
  }
}

class _InstantShortcut extends StatelessWidget {
  const _InstantShortcut({
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: NytoColors.orange.withValues(alpha: 0.55),
            ),
            gradient: LinearGradient(
              colors: [
                NytoColors.orange.withValues(alpha: 0.28),
                NytoColors.orange.withValues(alpha: 0.12),
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bolt_rounded,
                  size: 16,
                  color: NytoColors.orange,
                ),
                const SizedBox(width: 6),
                Text(
                  'Instant',
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NytoColors.cream,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: Colors.black.withValues(alpha: 0.28),
                  ),
                  child: Text(
                    '$count',
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: NytoColors.cream.withValues(alpha: 0.85),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: NytoColors.cream.withValues(alpha: 0.65),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeEmptyState extends StatelessWidget {
  const _HomeEmptyState({
    required this.locationLabel,
    required this.nextBookingOpensAt,
    required this.filtersActive,
    required this.onRefresh,
    required this.onChangeLocation,
  });

  final String locationLabel;
  final DateTime? nextBookingOpensAt;
  final bool filtersActive;
  final Future<void> Function() onRefresh;
  final VoidCallback onChangeLocation;

  String? get _countdown {
    final opens = nextBookingOpensAt;
    if (opens == null) return null;
    final left = opens.difference(DateTime.now());
    if (left.isNegative) return null;
    final d = left.inDays;
    final h = left.inHours % 24;
    final m = left.inMinutes % 60;
    if (d > 0) return '${d}d ${h}h ${m}m';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final countdown = _countdown;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_seat_outlined,
              size: 36,
              color: NytoColors.ctaSoft.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 14),
            Text(
              filtersActive
                  ? 'No tables match these filters'
                  : 'No tables in $locationLabel',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSerifDisplay(
                fontSize: 22,
                color: NytoColors.cream,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              filtersActive
                  ? 'Filters stack together. Clear one, or pick Any, to see more seats.'
                  : countdown == null
                      ? 'Try another area, or refresh when the next drop goes live.'
                      : 'Next booking window opens in $countdown.\nTables appear here dimmed until then.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 14,
                height: 1.4,
                color: NytoColors.cream.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 18),
            TextButton(
              onPressed: onChangeLocation,
              child: Text(
                'Change area',
                style: GoogleFonts.dmSans(
                  fontWeight: FontWeight.w700,
                  color: NytoColors.ctaSoft,
                ),
              ),
            ),
            TextButton(
              onPressed: () => onRefresh(),
              child: Text(
                'Refresh',
                style: GoogleFonts.dmSans(
                  fontWeight: FontWeight.w700,
                  color: NytoColors.cream.withValues(alpha: 0.55),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedTableCard extends StatelessWidget {
  const _FeaturedTableCard({required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final totalSeats = table.capacity.clamp(2, 8);
    final takenSeats = table.seatsTaken.clamp(0, totalSeats);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF15151A),
                Color(0xFF23141E),
                Color(0xFF3A1324),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF15151A).withValues(alpha: 0.22),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: NytoColors.cta,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'NEXT UP · ${table.tableTypeLabel.toUpperCase()}',
                          style: GoogleFonts.dmSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      table.seatMixLabel,
                      style: GoogleFonts.dmSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${table.weekday} · ${table.dateLabel}',
                style: GoogleFonts.dmSerifDisplay(
                  fontSize: 28,
                  height: 1.08,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${table.mealLabel} · ${table.timeLabel}',
                    style: GoogleFonts.dmSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      table.area,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (int i = 0; i < totalSeats; i++)
                    Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < takenSeats
                            ? NytoColors.cta
                            : Colors.white.withValues(alpha: 0.1),
                        border: Border.all(
                          color: i < takenSeats
                              ? Colors.white.withValues(alpha: 0.45)
                              : Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Icon(
                        i < takenSeats
                            ? Icons.person_rounded
                            : Icons.add_rounded,
                        size: 13,
                        color: i < takenSeats
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '₹${table.priceInr}',
                          style: GoogleFonts.dmSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: NytoColors.headline,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: NytoColors.headline,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenTableRow extends StatelessWidget {
  const _OpenTableRow({required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  ({Color tint, Color fg, IconData icon}) _badgeTheme() {
    switch (table.tableType) {
      case NytoTableType.singles:
        return (
          tint: const Color(0xFFFFF0F3),
          fg: const Color(0xFFFF385C),
          icon: Icons.favorite_rounded,
        );
      case NytoTableType.womenLed:
        return (
          tint: const Color(0xFFE6F7F0),
          fg: const Color(0xFF0F8A5F),
          icon: Icons.auto_awesome_rounded,
        );
      case NytoTableType.couples:
        return (
          tint: const Color(0xFFFEF3C7),
          fg: const Color(0xFFB45309),
          icon: Icons.wine_bar_rounded,
        );
      case NytoTableType.weekly:
        return (
          tint: const Color(0xFFF1F1F4),
          fg: const Color(0xFF111111),
          icon: Icons.restaurant_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _badgeTheme();
    final dateParts = table.dateLabel.trim().split(RegExp(r'\s+'));
    final dayNum = dateParts.isNotEmpty ? dateParts.first : '';
    final monthShort =
        dateParts.length > 1 ? dateParts.sublist(1).join(' ').toUpperCase() : '';
    final totalSeats = table.capacity.clamp(2, 8);
    final takenSeats = table.seatsTaken.clamp(0, totalSeats);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: NytoGlass.panel(
          borderRadius: 20,
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Editorial Date Tile (Luma / Airbnb style)
              Container(
                width: 60,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: theme.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      table.weekday.toUpperCase(),
                      style: GoogleFonts.dmSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: theme.fg,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      dayNum,
                      style: GoogleFonts.dmSerifDisplay(
                        fontSize: 24,
                        height: 1.05,
                        color: NytoColors.headline,
                      ),
                    ),
                    if (monthShort.isNotEmpty)
                      Text(
                        monthShort,
                        style: GoogleFonts.dmSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: NytoColors.subtext,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // Main Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: theme.tint,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(theme.icon, size: 11, color: theme.fg),
                              const SizedBox(width: 4),
                              Text(
                                table.tableTypeLabel.toUpperCase(),
                                style: GoogleFonts.dmSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: theme.fg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${table.mealLabel} · ${table.timeLabel}',
                      style: GoogleFonts.dmSans(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: NytoColors.headline,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 13.5,
                          color: NytoColors.muted,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            '${table.area} · ${table.city}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              color: NytoColors.subtext,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Visual 6-seat availability indicator
                    Row(
                      children: [
                        for (int i = 0; i < totalSeats; i++)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < takenSeats
                                  ? NytoColors.headline
                                  : NytoColors.cta.withValues(alpha: 0.25),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            table.seatMixLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: NytoColors.moss,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Price & Chevron
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '₹${table.priceInr}',
                    style: GoogleFonts.dmSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: NytoColors.headline,
                    ),
                  ),
                  Text(
                    'per seat',
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      color: NytoColors.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: NytoColors.muted,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstantRailCard extends StatelessWidget {
  const _InstantRailCard({required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 178,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: NytoColors.orange.withValues(alpha: 0.5),
                width: 1.2,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  NytoColors.orange.withValues(alpha: 0.28),
                  const Color(0xFF1A120C),
                  NytoColors.surfaceElevated,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: NytoColors.orange.withValues(alpha: 0.22),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: NytoColors.orange.withValues(alpha: 0.22),
                      ),
                      child: Text(
                        'INSTANT',
                        style: GoogleFonts.dmSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: NytoColors.orange,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      table.seatMixLabel,
                      style: GoogleFonts.dmSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: NytoColors.cream.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${table.weekday} ${table.dateLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSerifDisplay(
                    fontSize: 18,
                    color: NytoColors.cream,
                  ),
                ),
                const Spacer(),
                Text(
                  '${table.mealLabel} · ${table.timeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: NytoColors.cream,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  table.area,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    color: NytoColors.cream.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '₹${table.priceInr}',
                  style: GoogleFonts.dmSerifDisplay(
                    fontSize: 16,
                    color: NytoColors.cream,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingUpRailCard extends StatefulWidget {
  const _ComingUpRailCard({required this.table, required this.onTap});

  final UpcomingTable table;
  final VoidCallback onTap;

  @override
  State<_ComingUpRailCard> createState() => _ComingUpRailCardState();
}

class _ComingUpRailCardState extends State<_ComingUpRailCard> {
  Timer? _tick;
  String _opensLabel = '';

  String get _dayShort {
    final w = widget.table.weekday;
    if (w.length <= 3) return w.toUpperCase();
    return w.substring(0, 3).toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    _refreshLabel();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _refreshLabel();
    });
  }

  void _refreshLabel() {
    setState(() {
      _opensLabel = _opensInLabel(widget.table.bookingOpensAt);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    return SizedBox(
      width: 156,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(20),
          child: NytoGlass.panel(
            borderRadius: 20,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _dayShort,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: NytoColors.ctaSoft,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  table.dateLabel,
                  style: GoogleFonts.dmSerifDisplay(
                    fontSize: 20,
                    height: 1.05,
                    color: NytoColors.cream,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${table.mealLabel} · ${table.timeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: NytoColors.cream.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  table.area,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    color: NytoColors.cream.withValues(alpha: 0.45),
                  ),
                ),
                const Spacer(),
                Text(
                  _opensLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: NytoColors.ctaSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NytoBottomNav extends StatelessWidget {
  const _NytoBottomNav({
    required this.index,
    required this.onChanged,
  });

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: NytoColors.ground,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 1,
              color: NytoColors.border.withValues(alpha: 0.7),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  color: NytoColors.surfaceElevated,
                  border: Border.all(color: NytoColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF141416).withValues(alpha: 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                child: Row(
                  children: [
                    _NavItem(
                      icon: index == 0
                          ? Icons.home_rounded
                          : Icons.home_outlined,
                      label: 'Home',
                      selected: index == 0,
                      onTap: () => onChanged(0),
                    ),
                    _NavItem(
                      icon: index == 1
                          ? Icons.chat_bubble_rounded
                          : Icons.chat_bubble_outline_rounded,
                      label: 'Chat',
                      selected: index == 1,
                      onTap: () => onChanged(1),
                    ),
                    _NavItem(
                      icon: index == 2
                          ? Icons.confirmation_number_rounded
                          : Icons.confirmation_number_outlined,
                      label: 'Bookings',
                      selected: index == 2,
                      onTap: () => onChanged(2),
                    ),
                    _NavItem(
                      icon: index == 3
                          ? Icons.person_rounded
                          : Icons.person_outline_rounded,
                      label: 'Profile',
                      selected: index == 3,
                      onTap: () => onChanged(3),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
    final color = selected ? NytoColors.cta : NytoColors.muted;
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: NytoColors.ctaTint,
                )
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 3),
              Text(
                label,
                style: GoogleFonts.dmSans(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
