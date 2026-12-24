import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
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
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/data/spare_repository.dart';
import 'package:nyto_app/features/spares/post_spare_screen.dart';
import 'package:nyto_app/features/spares/spare_screen.dart';
import 'package:nyto_app/features/spares/widgets/spare_card.dart';

/// The Explore tab: "What's alive near you".
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, required this.controller, this.bottomInset = 0, this.onOpenRequests});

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
    // Introduce the host button, then fold it so it never sits on the plans.
    _fabFold = Timer(const Duration(milliseconds: 2600), () {
      if (mounted && _fabExtended) setState(() => _fabExtended = false);
    });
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

  /// The + button: host a plan, or post a spare ticket or spot.
  Future<void> _create() async {
    _dropFocus();
    final pick = await showDsSheet<int>(context, title: 'What are you up to?', builder: (ctx) => const _CreateChooser());
    if (!mounted) return;
    if (pick == 0) await _hostPlan();
    if (pick == 1) await _postSpare();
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
    _fabFold?.cancel();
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

  /// The host button folds to a round "+" while the user reads downward, so
  /// it never sits on a card; it unfolds when they scroll back up.
  bool _fabExtended = true;
  Timer? _fabFold;

  bool _onUserScroll(UserScrollNotification n) {
    if (n.depth != 0) return false; // ignore the horizontal rails
    final extended = switch (n.direction) {
      ScrollDirection.reverse => false,
      ScrollDirection.forward => true,
      ScrollDirection.idle => _fabExtended,
    };
    if (extended != _fabExtended) setState(() => _fabExtended = extended);
    return false;
  }

  Future<void> _hostPlan() async {
    _dropFocus();
    if (!await requireMember(context, face: JoinFace.host) || !mounted) return;
    final published = await HostPlanScreen.open(context);
    if (published == true) await _c.refresh();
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
                child: NotificationListener<UserScrollNotification>(
                  onNotification: _onUserScroll,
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
                        SliverToBoxAdapter(child: SizedBox(height: widget.bottomInset + 96)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: widget.bottomInset + 16,
            // Out of the way while typing a search.
            child: _searchFocus.hasFocus ? const SizedBox.shrink() : _HostPlanButton(extended: _fabExtended, onTap: _create),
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
          padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 8, DsSpace.gutter, 14),
          child: DsSectionHeader(hero: true, eyebrow: 'Curated experiences • ${_c.city}', title: 'What’s alive near you'),
        ),
        ExploreSearchField(controller: _search, focusNode: _searchFocus, onChanged: _c.setQuery),
        const SizedBox(height: 14),
        CategoryRibbon(selected: _c.filters.category, onSelect: _c.selectCategory),
        const SizedBox(height: 10),
        SecondaryFilterBar(filters: _c.filters, onChanged: _c.setFilters),
        const Padding(padding: EdgeInsets.only(top: 14), child: Divider()),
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
    final seen = <String>{};
    return [
      for (final p in plans)
        if (seen.add(p.id) && !p.startsAt.toLocal().isBefore(saturday) && p.startsAt.toLocal().isBefore(monday) && p.startsAt.isAfter(now))
          p,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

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
    final featured = feed.featured;
    var i = 0;
    Widget reveal(Widget child) => MediaQuery.disableAnimationsOf(context) ? child : NytoReveal(index: i++, child: child);

    final everything = [if (featured != null) featured, ...feed.forYou, ...feed.instant, ...feed.open];
    final day = TimelineLayout.build(everything, now);
    final weekend = browsing ? _weekendPlans(everything, now) : const <PlanCard>[];

    return [
      if (browsing && !day.isEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: DsSectionHeader(
                eyebrow: day.dayLabel == 'Today' ? 'Today • Live' : 'Tomorrow • Plan ahead',
                eyebrowIcon: LucideIcons.clock,
                eyebrowColor: DsColors.terracotta,
                title: day.dayLabel == 'Today' ? 'Your day, hour by hour' : 'Tomorrow, hour by hour',
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: DayTimeline(plans: everything, onOpen: _openPlan),
              ),
            ),
          ),
        ),
      if (browsing)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: DsSectionHeader(
                eyebrow: 'Spare spots • Free',
                eyebrowIcon: LucideIcons.ticket,
                eyebrowColor: DsColors.violet,
                title: _spares.isEmpty ? 'Got a spare ticket?' : 'Spare spots near you',
                trailing: _spares.isEmpty ? null : DsTextButton(label: 'Post one', icon: LucideIcons.plus, onPressed: _postSpare),
              ),
              child: _spares.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
                      child: _SpareInvite(onTap: _postSpare),
                    )
                  : SizedBox(
                      height: SpareCard.height + 18,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
                        clipBehavior: Clip.none,
                        itemCount: _spares.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, k) => SpareCard(spare: _spares[k], onOpen: () => _openSpare(_spares[k])),
                      ),
                    ),
            ),
          ),
        ),
      if (browsing && featured != null)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: const DsSectionHeader(
                eyebrow: 'Featured • Hand-picked',
                eyebrowIcon: LucideIcons.sparkles,
                eyebrowColor: DsColors.magenta,
                title: 'The one to book this week',
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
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
      if (browsing && feed.forYou.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: const DsSectionHeader(
                eyebrow: 'For your vibe',
                eyebrowIcon: LucideIcons.heart,
                eyebrowColor: DsColors.terracotta,
                title: 'Picked from what you love',
                subtitle: 'Based on the interests you chose. Change them in Profile.',
              ),
              child: SizedBox(
                height: 306,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
                  clipBehavior: Clip.none,
                  itemCount: feed.forYou.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, k) {
                    final p = feed.forYou[k];
                    return InstantPlanCard(plan: p, position: _c.position, onOpen: () => _openPlan(p), onBook: () => _book(p));
                  },
                ),
              ),
            ),
          ),
        ),
      if (weekend.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: DsSectionHeader(
                eyebrow: 'This weekend',
                eyebrowIcon: LucideIcons.calendarHeart,
                eyebrowColor: DsColors.amberDeep,
                title: 'Saturday and Sunday, sorted',
              ),
              child: SizedBox(
                height: 306,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
                  clipBehavior: Clip.none,
                  itemCount: weekend.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, k) {
                    final p = weekend[k];
                    return InstantPlanCard(plan: p, position: _c.position, onOpen: () => _openPlan(p), onBook: () => _book(p));
                  },
                ),
              ),
            ),
          ),
        ),
      if (browsing && _clubs.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: const DsSectionHeader(
                eyebrow: 'Clubs & creators',
                eyebrowIcon: LucideIcons.users,
                eyebrowColor: DsColors.violet,
                title: 'People who host great plans',
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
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
        ),
      if (feed.instant.isNotEmpty)
        SliverToBoxAdapter(
          child: reveal(
            _Section(
              header: const DsSectionHeader(
                eyebrow: 'Go out today • Instant',
                eyebrowIcon: LucideIcons.zap,
                title: 'Seats you can book right now',
              ),
              child: SizedBox(
                height: 306,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 14),
                  clipBehavior: Clip.none,
                  itemCount: feed.instant.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, k) {
                    final p = feed.instant[k];
                    return InstantPlanCard(plan: p, position: _c.position, onOpen: () => _openPlan(p), onBook: () => _book(p));
                  },
                ),
              ),
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: reveal(
          _Section(
            header: DsSectionHeader(
              eyebrow: searching ? 'Search results' : 'Open plans & communities',
              eyebrowColor: DsColors.violet,
              title: searching
                  ? 'Plans matching “${_c.filters.query}”'
                  : cat == DsCategory.all
                  ? 'Curated experiences taking bookings'
                  : '${cat.label} plans taking bookings',
              subtitle: feed.open.isEmpty
                  ? null
                  : '${feed.open.length} verified ${feed.open.length == 1 ? 'experience' : 'experiences'} near you',
            ),
            child: const SizedBox.shrink(),
          ),
        ),
      ),
      if (feed.open.isEmpty)
        SliverToBoxAdapter(
          child: _Notice(
            icon: LucideIcons.searchX,
            title: searching
                ? 'No plans match “${_c.filters.query}”'
                : filtered
                ? 'Nothing matches those filters'
                : 'No open plans right now',
            message: searching
                ? (cat != DsCategory.all || _c.filters.hasSecondary || !_c.isAllAreas
                      ? 'Your filters may be hiding it. Try All, or a shorter word.'
                      : 'Try a shorter word, like a place, an activity or a club name.')
                : filtered
                ? 'Try another day or category, or look across all of ${_c.city}.'
                : 'New plans drop every week. Check “Coming up” below.',
            action: filtered ? 'Show all plans' : null,
            onAction: filtered ? _showAll : null,
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
          sliver: SliverList.separated(
            itemCount: feed.open.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (_, k) {
              final p = feed.open[k];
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
      if (feed.comingSoon.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: DsSpace.section),
            child: _Section(
              header: const DsSectionHeader(
                eyebrow: 'Dropping soon',
                eyebrowColor: DsColors.magenta,
                title: 'Coming up soon',
                subtitle: 'Booking opens on the date shown. Tap to see what’s planned.',
              ),
              child: SizedBox(
                height: 168,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 4, DsSpace.gutter, 8),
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
        ),
    ];
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.header, required this.child});

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 0, DsSpace.gutter, 12), child: header),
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

class _HostPlanButton extends StatelessWidget {
  const _HostPlanButton({required this.extended, required this.onTap});

  final bool extended;
  final VoidCallback onTap;

  static const _duration = Duration(milliseconds: 240);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Create: host a plan or post a spare spot',
      child: NytoPressable(
        onTap: onTap,
        scale: 0.94,
        child: Container(
          height: 52,
          constraints: const BoxConstraints(minWidth: 52),
          padding: EdgeInsets.symmetric(horizontal: extended ? 20 : 0),
          decoration: BoxDecoration(
            gradient: DsGradients.brandWide,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            boxShadow: DsShadow.glow(DsColors.terracotta),
          ),
          child: AnimatedSize(
            duration: _duration,
            curve: Curves.easeOutCubic,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.plus, size: 20, color: Colors.white),
                if (extended) ...[const SizedBox(width: 8), Text('Create', maxLines: 1, style: DsText.button.c(Colors.white))],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Invites the first post when no one nearby has a spare yet.
class _SpareInvite extends StatelessWidget {
  const _SpareInvite({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 44,
            child: Stack(
              children: [
                for (final (i, k) in SpareKind.values.indexed)
                  Positioned(
                    left: i * 20.0,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: k.category.soft,
                        shape: BoxShape.circle,
                        border: Border.all(color: DsColors.card, width: 2),
                      ),
                      child: Icon(k.icon, size: 18, color: k.category.color),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('A ticket, a game spot, a seat', style: DsText.label),
                const SizedBox(height: 2),
                Text('Post it free. Someone nearby takes it.', style: DsText.caption),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

/// Two clear doors behind the + button.
class _CreateChooser extends StatelessWidget {
  const _CreateChooser();

  @override
  Widget build(BuildContext context) {
    Widget door(int value, IconData icon, Color tone, String title, String line) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DsCard(
        onTap: () => Navigator.of(context).pop(value),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(DsRadius.md)),
              child: Icon(icon, color: tone),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: DsText.headline),
                  const SizedBox(height: 2),
                  Text(line, style: DsText.caption),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        door(0, LucideIcons.sparkles, DsColors.terracotta, 'Host a plan', 'Pick a place and a time. NYTO fills the seats.'),
        door(1, LucideIcons.ticket, DsColors.violet, 'Post a spare', 'A spare movie ticket, a spot in a game or a seat at a table.'),
      ],
    );
  }
}
