import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/table.dart';
import 'package:nyto_app/features/booking/booking_opens_screen.dart';
import 'package:nyto_app/features/booking/booking_type_screen.dart';
import 'package:nyto_app/features/home/home_table_cards.dart' show tableTypeIcon;
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart'
    show onboardingRoute;
import 'package:nyto_app/features/table/table_menu_gallery.dart';

/// Table detail — the page a guest reads before reserving a seat.
///
/// Typographic cinematic hero (no venue photos exist in the data yet), then
/// the facts, how seating works, the menu, what's included and how payment
/// works. A sticky reserve bar carries the price and the one primary action.
class TableDetailScreen extends StatefulWidget {
  const TableDetailScreen({super.key, required this.table});

  final UpcomingTable table;

  @override
  State<TableDetailScreen> createState() => _TableDetailScreenState();
}

enum _CtaState { reserve, locked, full, started, closed }

class _TableDetailScreenState extends State<TableDetailScreen> {
  late UpcomingTable _table;

  /// Raw `/tables/:id` payload — carries menu, venue address and status,
  /// which [UpcomingTable] does not model.
  Map<String, dynamic>? _raw;
  bool _loading = true;
  String? _refreshError;
  bool _busy = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _table = widget.table;
    _refresh();
    // Keeps "Opens in 2d 4h" honest while the page is open.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _cta == _CtaState.locked) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (mounted && _refreshError != null) {
      setState(() => _refreshError = null);
    }
    try {
      final res = await tablesApi
          .getById(widget.table.id)
          .timeout(const Duration(seconds: 8));
      final raw = res['table'];
      if (raw is Map<String, dynamic>) {
        if (!mounted) return;
        setState(() {
          _raw = raw;
          _table = UpcomingTable.fromJson(raw);
          _loading = false;
        });
        return;
      }
      throw StateError('The table could not be loaded.');
    } on TimeoutException {
      _setRefreshError('The connection timed out.');
    } catch (err) {
      _setRefreshError(_errorText(err));
    }
  }

  void _setRefreshError(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _refreshError = message;
    });
  }

  // ── Derived data ──────────────────────────────────────────────────────

  String? get _status => _raw?['status'] as String?;

  _CtaState get _cta {
    final t = _table;
    final now = DateTime.now();
    final status = _status;
    if (status == 'CANCELLED' || status == 'COMPLETED') return _CtaState.closed;
    final starts = t.startsAt;
    if (starts != null && !now.isBefore(starts)) return _CtaState.started;
    if (t.seatsLeft <= 0) return _CtaState.full;
    if (!t.bookable) return _CtaState.locked;
    return _CtaState.reserve;
  }

  Map<String, dynamic>? get _menu {
    final m = _raw?['menu'];
    return m is Map<String, dynamic> ? m : null;
  }

  String? get _address {
    final v = _raw?['venue'];
    if (v is! Map) return null;
    final a = (v['address'] as String?)?.trim();
    return (a == null || a.isEmpty) ? null : a;
  }

  String get _matchingLine {
    final line = _table.matchingLine?.trim();
    if (line != null && line.isNotEmpty) return line;
    return _table.tableType == NytoTableType.singles
        ? 'This table welcomes all identities and orientations.'
        : 'Matched by age, interests, and personality.';
  }

  /// Customer-facing inclusions only — drop ops jargon.
  List<String> get _inclusions {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in _table.inclusions) {
      final item = raw.trim();
      if (item.isEmpty) continue;
      final lower = item.toLowerCase();
      if (lower.contains('facilitation') || lower == 'host') continue;
      if (seen.add(lower)) out.add(item);
    }
    return out;
  }

  // ── Actions ───────────────────────────────────────────────────────────

  Future<void> _onPrimary() async {
    if (_busy) return;
    final state = _cta;
    if (state != _CtaState.reserve && state != _CtaState.locked) return;
    setState(() => _busy = true);
    try {
      if (state == _CtaState.locked) {
        final opened = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => BookingOpensScreen(table: _table),
          ),
        );
        if (opened != true || !mounted) return;
        await _refresh();
        if (!mounted || _cta != _CtaState.reserve) return;
      }
      await Navigator.of(context).push(
        onboardingRoute(BookingTypeScreen(table: _table)),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_refresh());
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = _table;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduceMotion ? child : NytoReveal(index: i, child: child);

    final menu = _menu;
    final inclusions = _inclusions;

    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverSafeArea(
                  bottom: false,
                  sliver: SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      NytoSpace.gutter - 2,
                      NytoSpace.xxs,
                      NytoSpace.gutter,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          const NytoBackButton(),
                          const Spacer(),
                          AnimatedOpacity(
                            opacity: _loading ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: NytoColors.cta,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    NytoSpace.gutter,
                    NytoSpace.xs,
                    NytoSpace.gutter,
                    NytoSpace.section,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      reveal(0, _Hero(table: t)),
                      if (_refreshError != null) ...[
                        const SizedBox(height: NytoSpace.md),
                        NytoErrorBanner(
                          title: 'Couldn’t refresh this table',
                          message: '$_refreshError Showing the last seats '
                              'we know about.',
                          onRetry: _refresh,
                        ),
                      ],
                      const SizedBox(height: NytoSpace.lg),
                      reveal(1, _FactsCard(table: t, address: _address)),
                      const SizedBox(height: NytoSpace.section),
                      reveal(
                        2,
                        _SeatsSection(table: t, matchingLine: _matchingLine),
                      ),
                      const SizedBox(height: NytoSpace.section),
                      reveal(
                        3,
                        _MenuSection(
                          loading: _loading && _raw == null,
                          unavailable: !_loading && _raw == null,
                          menu: menu,
                        ),
                      ),
                      if (inclusions.isNotEmpty) ...[
                        const SizedBox(height: NytoSpace.section),
                        reveal(4, _IncludedSection(items: inclusions)),
                      ],
                      const SizedBox(height: NytoSpace.section),
                      reveal(5, _PaymentSection(table: t)),
                      const SizedBox(height: NytoSpace.section),
                      reveal(
                        6,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const NytoSectionHeader(
                              title: 'From NYTO kitchens',
                              subtitle: 'Moments from past dinners. '
                                  'Your menu is listed above.',
                            ),
                            const SizedBox(height: NytoSpace.sm),
                            TableMenuGallery(
                              tableId: t.id,
                              inclusions: t.inclusions,
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          _ReserveBar(
            table: t,
            state: _cta,
            busy: _busy,
            onPressed: _onPrimary,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Hero
// ═══════════════════════════════════════════════════════════════════════════

const _weekdayLong = {
  'Mon': 'Monday',
  'Tue': 'Tuesday',
  'Wed': 'Wednesday',
  'Thu': 'Thursday',
  'Fri': 'Friday',
  'Sat': 'Saturday',
  'Sun': 'Sunday',
};

String _seatsLeftLabel(UpcomingTable t) {
  if (t.seatsLeft <= 0) return 'Table is full';
  if (t.tableType == NytoTableType.couples) {
    final couples = t.seatsLeft ~/ 2;
    if (couples <= 0) return 'No couple spots left';
    return couples == 1 ? '1 couple spot left' : '$couples couple spots left';
  }
  return t.seatsLeft == 1 ? '1 seat left' : '${t.seatsLeft} seats left';
}

class _Hero extends StatelessWidget {
  const _Hero({required this.table});

  final UpcomingTable table;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final venue = (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : null;
    final day = _weekdayLong[t.weekday] ?? t.weekday;
    final vibe = t.vibeCopy?.trim();
    final white72 = Colors.white.withValues(alpha: 0.72);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${t.tableTypeLabel} table. $day, ${t.dateLabel}, '
          '${NytoFormat.time(t.timeLabel)}. ${venue ?? t.area}. '
          '${_seatsLeftLabel(t)}. ${vibe ?? ''}',
      child: Container(
        decoration: BoxDecoration(
          gradient: NytoGradients.cinematic,
          borderRadius: BorderRadius.circular(NytoRadius.hero),
          boxShadow: NytoShadow.hero,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(NytoRadius.hero),
          child: Stack(
            children: [
              // One soft pool of light — depth, not decoration.
              Positioned(
                top: -90,
                right: -70,
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        NytoColors.ctaSoft.withValues(alpha: 0.38),
                        NytoColors.ctaSoft.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NytoSpace.lg,
                  NytoSpace.lg,
                  NytoSpace.lg,
                  NytoSpace.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: NytoSpace.xs,
                      runSpacing: NytoSpace.xs,
                      children: [
                        NytoTag(
                          t.tableTypeLabel,
                          tone: NytoTagTone.onDark,
                          icon: tableTypeIcon(t.tableType),
                        ),
                        if (t.isInstant)
                          const NytoTag(
                            'Instant',
                            tone: NytoTagTone.onDark,
                            icon: Icons.bolt_rounded,
                          ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Text(
                      '${t.mealLabel} · ${NytoFormat.time(t.timeLabel)}'
                          .toUpperCase(),
                      style: NytoText.eyebrow.copyWith(color: white72),
                    ),
                    const SizedBox(height: NytoSpace.xs),
                    Text(
                      '$day,\n${t.dateLabel}',
                      style: NytoText.display.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: NytoSpace.md),
                    if (venue != null) ...[
                      Text(
                        venue,
                        style: NytoText.headline.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      [t.area, t.city]
                          .where((s) => s.trim().isNotEmpty)
                          .toSet()
                          .join(', '),
                      style: NytoText.footnote.copyWith(color: white72),
                    ),
                    if (vibe != null && vibe.isNotEmpty) ...[
                      const SizedBox(height: NytoSpace.lg),
                      Text(
                        '“$vibe”',
                        style: NytoText.body.copyWith(
                          fontSize: 16,
                          fontStyle: FontStyle.italic,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                    const SizedBox(height: NytoSpace.xl),
                    const NytoDivider(onDark: true),
                    const SizedBox(height: NytoSpace.md),
                    Row(
                      children: [
                        NytoSeatDots(
                          capacity: t.capacity,
                          taken: t.seatsTaken,
                          onDark: true,
                          size: 10,
                        ),
                        const SizedBox(width: NytoSpace.sm),
                        Expanded(
                          child: Text(
                            t.isInstant && t.seatsLeft > 0
                                ? 'Last chance — ${_seatsLeftLabel(t)}'
                                : _seatsLeftLabel(t),
                            style: NytoText.label.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Text(
                          'Table of ${t.capacity}',
                          style: NytoText.caption.copyWith(color: white72),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Facts — when / where / format
// ═══════════════════════════════════════════════════════════════════════════

class _FactsCard extends StatelessWidget {
  const _FactsCard({required this.table, this.address});

  final UpcomingTable table;
  final String? address;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final venue = (t.venueName?.trim().isNotEmpty ?? false) ? t.venueName! : t.area;
    final where = address ?? [t.area, t.city].where((s) => s.isNotEmpty).join(', ');
    final format = switch (t.tableType) {
      NytoTableType.couples => 'Three couples, one table of ${t.capacity}',
      NytoTableType.singles => 'Solo seats, table of ${t.capacity}',
      NytoTableType.womenLed => 'For verified women, table of ${t.capacity}',
      NytoTableType.weekly => 'Strangers, table of ${t.capacity}',
    };

    return NytoCard(
      padding: const EdgeInsets.symmetric(
        horizontal: NytoSpace.md,
        vertical: NytoSpace.xxs,
      ),
      child: Column(
        children: [
          _FactRow(
            icon: Icons.event_rounded,
            label: 'When',
            value: '${t.fullDateLabel} · ${NytoFormat.time(t.timeLabel)}',
          ),
          const NytoDivider(indent: 50),
          _FactRow(
            icon: Icons.place_outlined,
            label: venue,
            value: where,
            labelIsTitle: true,
          ),
          const NytoDivider(indent: 50),
          _FactRow(
            icon: tableTypeIcon(t.tableType),
            label: '${t.tableTypeLabel} table',
            value: format,
            labelIsTitle: true,
          ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.label,
    required this.value,
    this.labelIsTitle = false,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Title-first rows (venue name, format) read label as the strong line.
  final bool labelIsTitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NytoIconTile(icon: icon, size: 38),
          const SizedBox(width: NytoSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: labelIsTitle
                  ? [
                      Text(label, style: NytoText.bodyStrong),
                      const SizedBox(height: 2),
                      Text(value, style: NytoText.footnote),
                    ]
                  : [
                      Text(label, style: NytoText.caption),
                      const SizedBox(height: 2),
                      Text(value, style: NytoText.bodyStrong),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Seats + matching transparency
// ═══════════════════════════════════════════════════════════════════════════

class _SeatsSection extends StatelessWidget {
  const _SeatsSection({required this.table, required this.matchingLine});

  final UpcomingTable table;
  final String matchingLine;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final hasMix = t.womenSeated + t.menSeated + t.nonBinarySeated > 0 ||
        t.couplesConfirmed > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(
          title: 'Who you’ll sit with',
          subtitle: 'First names unlock 24 hours before.',
        ),
        const SizedBox(height: NytoSpace.sm),
        NytoCard(
          padding: const EdgeInsets.all(NytoSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${t.seatsTaken.clamp(0, t.capacity)}',
                    style: NytoText.figure.copyWith(fontSize: 32),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 3),
                    child: Text(
                      'of ${t.capacity} seats taken',
                      style: NytoText.footnote,
                    ),
                  ),
                  const Spacer(),
                  NytoSeatDots(
                    capacity: t.capacity,
                    taken: t.seatsTaken,
                    size: 12,
                  ),
                ],
              ),
              if (hasMix) ...[
                const SizedBox(height: NytoSpace.xs),
                Text(t.seatMixLabel, style: NytoText.caption),
              ],
              const SizedBox(height: NytoSpace.md),
              const NytoDivider(),
              const SizedBox(height: NytoSpace.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const NytoIconTile(
                    icon: Icons.auto_awesome_rounded,
                    size: 34,
                    accent: true,
                  ),
                  const SizedBox(width: NytoSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(matchingLine, style: NytoText.bodyStrong),
                        const SizedBox(height: 2),
                        Text(
                          'Every guest is identity-verified before they book.',
                          style: NytoText.footnote,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Menu
// ═══════════════════════════════════════════════════════════════════════════

/// One course line of a venue menu.
typedef MenuCourse = ({String label, String dishes});

/// "I FIRST — Burrata, heirloom tomato." → (label: First, dishes: …).
List<MenuCourse> parseMenuCourses(String? description) {
  if (description == null) return const [];
  final out = <MenuCourse>[];
  final pattern = RegExp(r'^(?:[IVXLC]+\.?\s+)?(.+?)\s+[—–]\s+(.+)$');
  for (final raw in description.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final m = pattern.firstMatch(line);
    if (m != null && m.group(1)!.length <= 24) {
      final label = m.group(1)!.trim().toLowerCase();
      out.add((
        label: label.isEmpty ? '' : label[0].toUpperCase() + label.substring(1),
        dishes: m.group(2)!.trim(),
      ));
    } else {
      out.add((label: '', dishes: line));
    }
  }
  return out;
}

String _romanFor(int i) =>
    const ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII'][i.clamp(0, 7)];

/// Human label + icon for a menu's dietary type.
(String, IconData)? dietaryLabel(String? raw) => switch (raw) {
      'VEGETARIAN' => ('Vegetarian', Icons.eco_outlined),
      'VEGAN' => ('Vegan', Icons.eco_rounded),
      'NON_VEGETARIAN' => ('Non-vegetarian', Icons.set_meal_outlined),
      _ => null,
    };

class _MenuSection extends StatelessWidget {
  const _MenuSection({
    required this.loading,
    required this.menu,
    this.unavailable = false,
  });

  /// The detail request failed, so we genuinely don't know the menu.
  final bool unavailable;

  final bool loading;
  final Map<String, dynamic>? menu;

  @override
  Widget build(BuildContext context) {
    final name = (menu?['name'] as String?)?.trim();
    final courses = parseMenuCourses(menu?['description'] as String?);
    final diet = dietaryLabel(menu?['dietaryType'] as String?);

    final Widget body;
    if (loading) {
      body = NytoCard(
        key: const ValueKey('menu-loading'),
        padding: const EdgeInsets.all(NytoSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(height: NytoSpace.lg),
              const NytoSkeleton(width: 64, height: 12),
              const SizedBox(height: NytoSpace.xs),
              const NytoSkeleton(height: 14),
            ],
          ],
        ),
      );
    } else if (menu == null || (courses.isEmpty && (name == null || name.isEmpty))) {
      body = NytoCard(
        key: const ValueKey('menu-empty'),
        padding: const EdgeInsets.all(NytoSpace.lg),
        child: Row(
          children: [
            const NytoIconTile(icon: Icons.menu_book_outlined, size: 38),
            const SizedBox(width: NytoSpace.sm),
            Expanded(
              child: Text(
                unavailable
                    ? 'We couldn’t load the menu right now. Tap “Try again” '
                        'above to reload it.'
                    : 'The venue hasn’t published this menu yet. It will '
                        'appear here before the night.',
                style: NytoText.callout,
              ),
            ),
          ],
        ),
      );
    } else {
      body = NytoCard(
        key: const ValueKey('menu'),
        padding: const EdgeInsets.all(NytoSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (diet != null) ...[
              NytoTag(diet.$1, icon: diet.$2, tone: NytoTagTone.accent),
              const SizedBox(height: NytoSpace.md),
            ],
            for (var i = 0; i < courses.length; i++) ...[
              if (i > 0) ...[
                const SizedBox(height: NytoSpace.md),
                const NytoDivider(),
                const SizedBox(height: NytoSpace.md),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      _romanFor(i),
                      style: NytoText.title3.copyWith(color: NytoColors.cta),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (courses[i].label.isNotEmpty) ...[
                          Text(
                            courses[i].label.toUpperCase(),
                            style: NytoText.eyebrow,
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(courses[i].dishes, style: NytoText.body),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            if (courses.isEmpty && name != null)
              Text(
                'The full course list is shared closer to the night.',
                style: NytoText.callout,
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NytoSectionHeader(
          title: 'The menu',
          subtitle: (name != null && name.isNotEmpty)
              ? name
              : 'One set menu, shared by the table.',
        ),
        const SizedBox(height: NytoSpace.sm),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: body,
        ),
      ],
    );
  }
}

class _IncludedSection extends StatelessWidget {
  const _IncludedSection({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(title: 'What’s included'),
        const SizedBox(height: NytoSpace.sm),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: NytoSpace.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 20,
                    color: NytoColors.cta,
                  ),
                ),
                const SizedBox(width: NytoSpace.sm),
                Expanded(child: Text(item, style: NytoText.body)),
              ],
            ),
          ),
      ],
    );
  }
}

class _PaymentSection extends StatelessWidget {
  const _PaymentSection({required this.table});

  final UpcomingTable table;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final allIn = t.paymentType == TablePaymentType.allInclusive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NytoSectionHeader(title: 'How payment works'),
        const SizedBox(height: NytoSpace.sm),
        NytoCard(
          padding: const EdgeInsets.all(NytoSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  NytoTag(
                    t.paymentTypeLabel,
                    tone: NytoTagTone.ink,
                    icon: allIn
                        ? Icons.restaurant_menu_rounded
                        : Icons.receipt_long_outlined,
                  ),
                ],
              ),
              const SizedBox(height: NytoSpace.sm),
              Text(
                allIn
                    ? 'Your seat covers the set menu. Nothing to split when '
                        'the plates are cleared.'
                    : 'Your seat price reserves your place. You order and pay '
                        'for your own food at the venue.',
                style: NytoText.callout,
              ),
              const SizedBox(height: NytoSpace.md),
              const NytoDivider(),
              const SizedBox(height: NytoSpace.md),
              _PriceLine(
                label: 'Seat price',
                value: NytoFormat.inr(t.priceInr),
              ),
              const SizedBox(height: NytoSpace.xs),
              const _PriceLine(label: 'GST', value: '5% at checkout'),
              const SizedBox(height: NytoSpace.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.undo_rounded,
                    size: 18,
                    color: NytoColors.subtext,
                  ),
                  const SizedBox(width: NytoSpace.xs),
                  Expanded(
                    child: Text(
                      'Cancel before the night starts and we refund your '
                      'payment.',
                      style: NytoText.footnote,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PriceLine extends StatelessWidget {
  const _PriceLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: NytoText.callout)),
        Text(value, style: NytoText.bodyStrong),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Sticky reserve bar
// ═══════════════════════════════════════════════════════════════════════════

String _untilLabel(Duration d) {
  if (d.inDays > 0) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
  final m = d.inMinutes < 1 ? 1 : d.inMinutes;
  return '${m}m';
}

class _ReserveBar extends StatelessWidget {
  const _ReserveBar({
    required this.table,
    required this.state,
    required this.busy,
    required this.onPressed,
  });

  final UpcomingTable table;
  final _CtaState state;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final bottom = MediaQuery.paddingOf(context).bottom;

    final String label;
    final String note;
    var enabled = true;
    switch (state) {
      case _CtaState.reserve:
        label = 'Reserve';
        note = '+ 5% GST · ${t.paymentTypeLabel.toLowerCase()}';
      case _CtaState.locked:
        final opens = t.bookingOpensAt;
        final left = opens?.difference(DateTime.now());
        label = (left == null || left.isNegative)
            ? 'See when it opens'
            : 'Opens in ${_untilLabel(left)}';
        note = 'Booking isn’t open yet';
      case _CtaState.full:
        label = 'Table is full';
        note = 'Every seat is taken';
        enabled = false;
      case _CtaState.started:
        label = 'Already started';
        note = 'This night has begun';
        enabled = false;
      case _CtaState.closed:
        label = 'Not available';
        note = 'This night is closed';
        enabled = false;
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.sm,
        NytoSpace.gutter,
        NytoSpace.sm + (bottom > 0 ? bottom : NytoSpace.xs),
      ),
      decoration: const BoxDecoration(
        color: NytoColors.surfaceElevated,
        border: Border(top: BorderSide(color: NytoColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: '${NytoFormat.inr(t.priceInr)} per seat. $note.',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: NytoFormat.inr(t.priceInr),
                          style: NytoText.figure,
                        ),
                        TextSpan(text: '  / seat', style: NytoText.footnote),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.caption.copyWith(
                      color: NytoColors.subtext,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: NytoSpace.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: NytoButton(
              label: label,
              expand: false,
              loading: busy,
              icon: state == _CtaState.locked
                  ? Icons.lock_clock_outlined
                  : null,
              onPressed: enabled ? onPressed : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Readable text for any thrown error — API messages pass through verbatim.
String _errorText(Object err) {
  final s = err.toString();
  return s
      .replaceFirst(RegExp(r'^(Exception|Bad state|StateError):\s*'), '')
      .trim();
}
