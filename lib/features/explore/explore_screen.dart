import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_controller.dart';
import 'package:nyto_app/features/explore/plan_booking.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';
import 'package:nyto_app/features/explore/widgets/explore_filters.dart';
import 'package:nyto_app/features/explore/widgets/explore_header.dart';
import 'package:nyto_app/features/explore/widgets/day_timeline.dart';
import 'package:nyto_app/features/explore/widgets/plan_cards.dart';
import 'package:nyto_app/features/activity/activity_sheet.dart';
import 'package:nyto_app/features/clubs/club_screen.dart';
import 'package:nyto_app/features/clubs/clubs_sheet.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/widgets/explore_discovery.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/post_spare_screen.dart';
import 'package:nyto_app/features/spares/spare_screen.dart';
import 'package:nyto_app/features/spares/widgets/spare_card.dart';

/// The Explore tab: "What's alive near you".
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, required this.controller, this.bottomInset = 0, this.onOpenRequests, this.refreshSignal});

  /// Fires after the member hosts or posts something from the Host button.
  final Listenable? refreshSignal;

  /// Takes the member to Chats › Requests (from the Activity sheet).
  final VoidCallback? onOpenRequests;

  final ExploreController controller;

  /// Space reserved at the bottom for the floating navigation bar.
  final double bottomInset;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  ExploreController get _c => widget.controller;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// Leaving Explore must not hand focus back to the search box on return,
  /// or the keyboard pops up over the feed.
  void _dropFocus() => _searchFocus.unfocus(disposition: UnfocusDisposition.scope);

  /// Clubs for the discovery row. Loaded once; a failure just hides the row.
  List<ClubSummary> _clubs = const [];

  /// Spare tickets and spots nearby, nearest first. A failure hides the row.
  List<Spare> _spares = const [];

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_refreshAll);
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _search.text = _c.filters.query;
    _loadClubs();
    _loadSpares();
  }

  Future<void> _loadSpares() async {
    try {
      final pos = _c.position ?? await UserPosition.lastKnown();
      final spares = await spareRepository.nearby(lat: pos?.latitude, lng: pos?.longitude);
      if (mounted) setState(() => _spares = spares);
    } catch (_) {
      // Optional row: Explore works without it.
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_c.refresh(), _loadSpares()]);
  }

  Future<void> _openSpare(Spare s) async {
    _dropFocus();
    final changed = await SpareScreen.open(context, s);
    if (changed == true && mounted) await _loadSpares();
  }

  Future<void> _postSpare() async {
    _dropFocus();
    if (!await requireMember(context, face: JoinFace.spare) || !mounted) return;
    final posted = await PostSpareScreen.open(context);
    if (posted == true && mounted) await _loadSpares();
  }

  Future<void> _loadClubs() async {
    try {
      final clubs = await clubsRepository.list();
      if (!mounted) return;
      setState(() => _clubs = clubs.take(10).toList(growable: false));
    } catch (_) {
      // Optional row: Explore works without it.
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_refreshAll);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _showAll() async {
    _search.clear();
    await _c.setArea('ALL');
    _c.clearFilters();
  }

  Future<void> _openPlan(PlanCard plan) async {
    _dropFocus();
    await Navigator.of(context).push(PlanDetailScreen.route(plan, position: _c.position));
    if (mounted) await _c.refresh();
  }

  Future<void> _book(PlanCard plan) async {
    _dropFocus();
    await PlanBooking.start(context, plan);
    if (mounted) await _c.refresh();
  }

  void _openCommunity(PlanCommunity community) {
    _dropFocus();
    ClubScreen.open(context, community.id);
  }

  Future<void> _pickLocation() async {
    final area = await showLocationSheet(context, city: _c.city, area: _c.area);
    if (area != null) await _c.setArea(area);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Stack(
        children: [
          Column(
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top),
              ExploreTopBar(
                city: _c.city,
                area: _c.area,
                onLocation: _pickLocation,
                onClubs: () => showClubsSheet(context),
                onNotifications: () async {
                  if (!await requireMember(context, face: JoinFace.activity) || !context.mounted) return;
                  await showActivitySheet(context, onOpenRequests: widget.onOpenRequests ?? () {});
                },
              ),
              SizedBox(
                height: 2,
                child: AnimatedOpacity(
                  opacity: _c.loading && !_c.showSkeleton ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const LinearProgressIndicator(minHeight: 2, backgroundColor: Colors.transparent),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: DsColors.terracotta,
                  backgroundColor: DsColors.card,
                  onRefresh: _refreshAll,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverToBoxAdapter(child: _intro()),
                      ..._body(),
                      SliverToBoxAdapter(child: SizedBox(height: widget.bottomInset + 24)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _intro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 6, DsSpace.gutter, 14),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('What’s on in ${_c.area == 'ALL' || _c.area.isEmpty ? _c.city : _c.area}', maxLines: 1, style: DsText.title1),
          ),
        ),
        ExploreSearchField(controller: _search, focusNode: _searchFocus, onChanged: _c.setQuery),
        const SizedBox(height: 14),
        CategoryRibbon(selected: _c.filters.category, onSelect: _c.selectCategory),
        const SizedBox(height: 10),
        SecondaryFilterBar(filters: _c.filters, onChanged: _c.setFilters),
        const SizedBox(height: 4),
      ],
    );
  }

  /// Plans on the coming Saturday and Sunday (this weekend, if it is one now).
  static List<PlanCard> _weekendPlans(List<PlanCard> plans, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final saturday = today.weekday == DateTime.sunday
        ? today.subtract(const Duration(days: 1))
        : today.add(Duration(days: DateTime.saturday - today.weekday));
    final monday = saturday.add(const Duration(days: 2));
    return [
      for (final p in plans)
        if (!p.startsAt.toLocal().isBefore(saturday) && p.startsAt.toLocal().isBefore(monday) && p.startsAt.isAfter(now)) p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Widget _rail(List<PlanCard> plans) => SizedBox(
    height: 306,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 4),
      clipBehavior: Clip.none,
      itemCount: plans.length,
      separatorBuilder: (_, __) => const SizedBox(width: 12),
      itemBuilder: (_, k) {
        final p = plans[k];
        return InstantPlanCard(plan: p, position: _c.position, onOpen: () => _openPlan(p), onBook: () => _book(p));
      },
    ),
  );

  List<Widget> _body() {
    if (_c.showSkeleton) return [const SliverToBoxAdapter(child: _FeedSkeleton())];

    final feed = _c.feed;
    if (_c.error != null && feed.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _Notice(
            icon: LucideIcons.wifiOff,
            title: 'Explore didn’t load',
            message: _c.error!,
            action: 'Try again',
            onAction: _refreshAll,
          ),
        ),
      ];
    }

    final now = DateTime.now();
    final cat = _c.filters.category;
    final searching = _c.filters.isSearching;
    final filtered = cat != DsCategory.all || _c.filters.hasSecondary || !_c.isAllAreas || searching;
    final browsing = !filtered;
    final featured = browsing ? feed.featured : null;
    var i = 0;
    Widget reveal(Widget child) => MediaQuery.disableAnimationsOf(context) ? child : NytoReveal(index: i++, child: child);

    // Every plan appears in one row only, so scrolling always shows something new.
    final shown = <String>{if (featured != null) featured.id};
    List<PlanCard> fresh(Iterable<PlanCard> plans) => [
      for (final p in plans)
        if (shown.add(p.id)) p,
    ];

    final everything = [if (feed.featured != null) feed.featured!, ...feed.forYou, ...feed.instant, ...feed.open];
    final day = TimelineLayout.build(everything, now);
    final forYou = browsing ? fresh(feed.forYou) : const <PlanCard>[];
    final weekend = browsing ? fresh(_weekendPlans(everything, now)) : const <PlanCard>[];
    final instant = browsing ? fresh(feed.instant) : const <PlanCard>[];
    final rest = browsing ? fresh(feed.open) : feed.open;
    final today = day.dayLabel == 'Today';

    return [
      if (browsing && !day.isEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              title: today ? 'Today' : 'Tomorrow',
              subtitle: today ? 'Hour by hour, from now' : 'Plan ahead, hour by hour',
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: DayTimeline(plans: everything, onOpen: _openPlan),
              ),
            ),
          ),
        ),
      if (featured != null)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              title: 'Featured this week',
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
                child: EditorialPlanCard(
                  plan: featured,
                  position: _c.position,
                  onOpen: () => _openPlan(featured),
                  onOpenCommunity: featured.community == null ? null : () => _openCommunity(featured.community!),
                ),
              ),
            ),
          ),
        ),
      if (forYou.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(_Section(title: 'For you', subtitle: 'Matched to your interests', child: _rail(forYou))),
        ),
      if (weekend.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(_Section(title: 'This weekend', subtitle: 'Saturday and Sunday', child: _rail(weekend))),
        ),
      if (instant.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(_Section(title: 'Book instantly', subtitle: 'Seats confirmed the moment you pay', child: _rail(instant))),
        ),
      if (browsing && _spares.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              title: 'Spare spots near you',
              subtitle: 'Tickets and seats people are passing on',
              action: DsTextButton(label: 'Post one', icon: LucideIcons.plus, onPressed: _postSpare),
              child: SizedBox(
                height: SpareCard.height + 6,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 4),
                  clipBehavior: Clip.none,
                  itemCount: _spares.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, k) => SpareCard(spare: _spares[k], onOpen: () => _openSpare(_spares[k])),
                ),
              ),
            ),
          ),
        ),
      if (browsing && _clubs.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              title: 'Clubs & venues',
              subtitle: 'The people and places behind the plans',
              action: DsTextButton(label: 'See all', onPressed: () => showClubsSheet(context)),
              child: ClubsStrip(
                clubs: _clubs,
                onOpen: (club) {
                  _dropFocus();
                  ClubScreen.open(context, club.id);
                },
                onSeeAll: () => showClubsSheet(context),
              ),
            ),
          ),
        ),
      if (rest.isNotEmpty || filtered)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              title: searching
                  ? 'Results for “${_c.filters.query}”'
                  : filtered
                  ? (cat == DsCategory.all ? 'Plans that match' : '${cat.label} plans')
                  : 'More to explore',
              subtitle: rest.isEmpty ? null : '${rest.length} ${rest.length == 1 ? 'plan' : 'plans'} taking bookings',
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      if (rest.isEmpty && filtered)
        SliverToBoxAdapter(
          child: _Notice(
            icon: LucideIcons.searchX,
            title: searching ? 'Nothing for “${_c.filters.query}”' : 'Nothing matches those filters',
            message: searching
                ? (cat != DsCategory.all || _c.filters.hasSecondary || !_c.isAllAreas
                      ? 'Your filters may be hiding it. Try All, or a shorter word.'
                      : 'Try a shorter word, like a place, an activity or a club.')
                : 'Try another day or kind of plan, or look across all of ${_c.city}.',
            action: 'Show all plans',
            onAction: _showAll,
          ),
        )
      else if (rest.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
          sliver: SliverList.separated(
            itemCount: rest.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (_, k) {
              final p = rest[k];
              final community = p.community;
              return EditorialPlanCard(
                plan: p,
                position: _c.position,
                onOpen: () => _openPlan(p),
                onOpenCommunity: community == null ? null : () => _openCommunity(community),
              );
            },
          ),
        ),
      if (browsing && everything.isEmpty)
        const SliverToBoxAdapter(
          child: _Notice(
            icon: LucideIcons.calendarClock,
            title: 'No open plans right now',
            message: 'New plans go up every day. Pull down to refresh, or host one yourself.',
          ),
        ),
      if (feed.comingSoon.isNotEmpty)
        SliverToBoxAdapter(
          child: _Section(
            title: 'Opening soon',
            subtitle: 'Booking opens on the date shown',
            child: SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 4),
                clipBehavior: Clip.none,
                itemCount: feed.comingSoon.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, k) {
                  final p = feed.comingSoon[k];
                  return ComingSoonTile(plan: p, now: now, onTap: () => _openPlan(p));
                },
              ),
            ),
          ),
        ),
    ];
  }
}

/// One feed section: a plain title, an optional one-line subtitle and action,
/// then its content. No eyebrows: one clear name per row.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle, this.action});

  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: DsText.title3),
                      if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: DsText.caption)],
                    ],
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, required this.message, this.action, this.onAction});

  final IconData icon;
  final String title;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 0),
      child: DsCard(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: DsColors.terracottaSoft, borderRadius: BorderRadius.circular(DsRadius.sm)),
              child: Icon(icon, size: 22, color: DsColors.terracotta),
            ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: DsText.bodyStrong),
            const SizedBox(height: 4),
            Text(message, textAlign: TextAlign.center, style: DsText.callout),
            if (action != null) ...[const SizedBox(height: 16), DsButton(action!, size: DsButtonSize.md, onTap: onAction)],
          ],
        ),
      ),
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 24, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DsSkeleton(width: 150, height: 12),
          const SizedBox(height: 8),
          const DsSkeleton(width: 240, height: 22),
          const SizedBox(height: 14),
          SizedBox(
            height: 290,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              children: const [
                DsSkeleton(width: InstantPlanCard.width, height: 290, radius: DsRadius.lg),
                SizedBox(width: 12),
                DsSkeleton(width: InstantPlanCard.width, height: 290, radius: DsRadius.lg),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const Padding(
            padding: EdgeInsets.only(right: DsSpace.gutter),
            child: DsSkeleton(height: 330, radius: DsRadius.lg),
          ),
        ],
      ),
    );
  }
}
