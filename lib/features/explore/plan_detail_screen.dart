import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:nyto_app/core/format.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/nyto_status_bar_veil.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart' show EntryPass;
import 'package:nyto_app/features/chats/group_chat_screen.dart' show showPassQr;
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/plan_booking.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/explore/widgets/plan_cards.dart';
import 'package:nyto_app/features/clubs/club_screen.dart';
import 'package:nyto_app/features/explore/widgets/plan_food.dart';
import 'package:nyto_app/features/venues/venue_screen.dart';
import 'package:nyto_app/features/host/hosted_plan_screen.dart';
import 'package:nyto_app/app/session.dart';
import 'package:share_plus/share_plus.dart';

/// Plan detail. Renders immediately from the card, then fills in the
/// detail fields (gallery, readiness notes) when they arrive.
class PlanDetailScreen extends StatefulWidget {
  const PlanDetailScreen({super.key, required this.plan, this.position, this.heroTag});

  final PlanCard plan;
  final Position? position;

  /// The photo tag of the card that opened this page, so only it flies here.
  final String? heroTag;

  static Route<void> route(PlanCard plan, {Position? position}) {
    final heroTag = PlanHero.take() ?? planHeroTag(plan);
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => PlanDetailScreen(plan: plan, position: position, heroTag: heroTag),
      transitionsBuilder: (_, anim, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  @override
  State<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<PlanDetailScreen> {
  late PlanCard _plan = widget.plan;
  PlanDetail? _detail;
  String? _error;
  bool _booking = false;
  bool _byCab = true;

  /// Set when this plan is closed to the viewer before they even try, such as
  /// a women-led table for a member whose profile says man.
  String? _blocked;

  @override
  void initState() {
    super.initState();
    _load();
    _checkAudience();
  }

  Future<void> _checkAudience() async {
    if (_plan.audience != PlanAudience.womenLed) return;
    final user = await NytoSession.currentUser();
    final g = (user?.gender ?? '').trim().toLowerCase();
    if (!mounted) return;
    if (const ['man', 'men', 'male', 'm', 'boy'].contains(g)) setState(() => _blocked = 'For women only');
  }

  Future<void> _load() async {
    try {
      final d = await exploreRepository.detail(_plan.source, _plan.id);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _plan = d.card;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Some details didn’t load. Pull down to retry.');
    }
  }

  /// Hosts manage their plan (guests, door, cancel) on its own page.
  Future<void> _manageHosting() async {
    await HostedPlanScreen.open(context, _plan.id);
    if (!mounted) return;
    try {
      await exploreRepository.detail(_plan.source, _plan.id);
      await _load();
    } catch (_) {
      // Cancelled while managing: it is gone from Explore.
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  Future<void> _reserve() async {
    if (_booking) return;
    // A guest's tap on Join turns this plan into their join card, then carries on.
    if (!await requireMember(context, face: JoinFace.plan(_plan)) || !mounted) {
      await _load();
      return;
    }
    setState(() => _booking = true);
    HapticFeedback.mediumImpact();
    try {
      await PlanBooking.start(context, _plan);
    } finally {
      if (mounted) setState(() => _booking = false);
      await _load();
    }
  }

  void _share() {
    final p = _plan;
    SharePlus.instance.share(ShareParams(text: '${p.title} · ${ExploreFormat.when(p.startsAt)} · ${p.whereLine(', ')}\nJoin me on NYTO.'));
  }

  @override
  Widget build(BuildContext context) {
    final p = _plan;
    final d = _detail;
    final top = MediaQuery.paddingOf(context).top;
    var i = 0;
    Widget reveal(Widget w) => MediaQuery.disableAnimationsOf(context) ? w : NytoReveal(index: i++, child: w);

    // Pushed above the shell, so it carries the design-system theme itself.
    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: DsSystemUi.onPhoto,
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: Column(
            children: [
              Expanded(
                // The dark header covers the status bar itself, so keep the
                // app-wide cream veil from cutting across it.
                child: NytoStatusBarOptOut(
                  child: RefreshIndicator(
                    color: DsColors.terracotta,
                    edgeOffset: top,
                    onRefresh: _load,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      slivers: [
                        _HeroHeader(plan: p, heroTag: widget.heroTag, onShare: _share, onCommunity: _openCommunity),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 20, DsSpace.gutter, 24),
                          sliver: SliverList.list(
                            children: [
                              reveal(_Facts(plan: p)),
                              const SizedBox(height: 14),
                              if (p.venue case final v?) ...[
                                reveal(_HostedAtCard(plan: p, venue: v, onOpen: _openVenue)),
                                const SizedBox(height: 18),
                              ] else
                                const SizedBox(height: 4),
                              if (UserPosition.kmTo(p.location, widget.position) != null) ...[
                                reveal(
                                  _TravelCard(
                                    plan: p,
                                    position: widget.position!,
                                    byCab: _byCab,
                                    onMode: (v) => setState(() => _byCab = v),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (d?.description case final desc? when desc.isNotEmpty && desc != p.subtitle) ...[
                                reveal(Text(desc, style: DsText.body)),
                                const SizedBox(height: 18),
                              ] else if (p.subtitle case final s?) ...[
                                reveal(Text(s, style: DsText.quote)),
                                const SizedBox(height: 18),
                              ],
                              if (d == null && _error == null)
                                const DsSkeleton(height: 190, radius: DsRadius.lg)
                              else if (d != null) ...[
                                reveal(_ReadinessCard(plan: p, detail: d)),
                                const SizedBox(height: 22),
                                if (d.gallery.length > 1) ...[
                                  reveal(_Gallery(photos: d.gallery, category: p.category)),
                                  const SizedBox(height: 22),
                                ],
                              ],
                              if (_error != null && d == null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: Text(_error!, style: DsText.callout),
                                ),
                              reveal(_GuaranteeCard(plan: p)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _ReserveBar(
                plan: p,
                busy: _booking,
                onReserve: _reserve,
                blocked: _blocked,
                myPass: _detail?.myPass,
                onManageHosting: _detail?.hostedByMe == true ? _manageHosting : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The badge opens whoever is behind the plan: the club, else the venue.
  void _openCommunity() {
    final c = _plan.community;
    if (c != null) {
      ClubScreen.open(context, c.id);
    } else {
      _openVenue();
    }
  }

  void _openVenue() {
    final v = _plan.venue;
    if (v == null) return;
    HapticFeedback.selectionClick();
    VenueScreen.open(context, v, photo: _plan.photo);
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.plan, required this.heroTag, required this.onShare, required this.onCommunity});

  final PlanCard plan;
  final String? heroTag;
  final VoidCallback onShare;
  final VoidCallback onCommunity;

  @override
  Widget build(BuildContext context) {
    final c = plan.category;
    final tappable = plan.community != null || plan.venue != null;
    final badge = DsBadge(plan.badge, color: c.color, trailing: tappable ? LucideIcons.chevronRight : null);
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: 330,
      backgroundColor: Color.lerp(c.color, const Color(0xFF0B0B0F), 0.72),
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      systemOverlayStyle: DsSystemUi.onPhoto,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: GlassCircle(icon: LucideIcons.arrowLeft, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
      ),
      leadingWidth: 60,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: GlassCircle(icon: LucideIcons.share2, label: 'Share', onTap: onShare),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        centerTitle: true,
        title: CollapsedTitle(plan.title),
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: heroTag ?? planHeroTag(plan),
              child: DsPhoto(plan.photo, category: c),
            ),
            const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photoHeader)),
            Positioned(
              left: DsSpace.gutter,
              right: DsSpace.gutter,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: tappable ? NytoPressable(onTap: onCommunity, scale: 0.95, child: badge) : badge,
                      ),
                      if (plan.dietary case final d?) ...[const SizedBox(width: 8), DietaryPill(d, onPhoto: true)],
                      if (plan.paymentNote case final note? when plan.dietary == null) ...[const SizedBox(width: 8), DsGlassPill(note)],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(ExploreFormat.when(plan.startsAt), style: DsText.labelSm.c(DsColors.dateGold)),
                  const SizedBox(height: 4),
                  Text(
                    plan.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    // Long titles step down a size rather than lose words.
                    style: (plan.title.length > 28 ? DsText.title2 : DsText.title1).c(Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(LucideIcons.mapPin, size: 14, color: Colors.white70),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          plan.whereLine(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.caption.c(Colors.white.withValues(alpha: 0.88)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bar's one-line title, shown only once the photo has scrolled away.
/// Reads the collapse state Flutter's [FlexibleSpaceBar] already publishes,
/// instead of measuring the bar a second time.
class CollapsedTitle extends StatelessWidget {
  const CollapsedTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final bar = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final collapsed = bar == null || bar.currentExtent <= bar.minExtent + 24;
    return AnimatedOpacity(
      opacity: collapsed ? 1 : 0,
      duration: const Duration(milliseconds: 160),
      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.labelSm.c(Colors.white)),
    );
  }
}

class GlassCircle extends StatelessWidget {
  const GlassCircle({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        button: true,
        label: label,
        child: NytoPressable(
          onTap: onTap,
          scale: 0.9,
          // Frosted, with a hairline edge, so it reads on any photo: dark or light.
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.34),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, size: 20, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TravelCard extends StatelessWidget {
  const _TravelCard({required this.plan, required this.position, required this.byCab, required this.onMode});

  final PlanCard plan;
  final Position position;
  final bool byCab;
  final ValueChanged<bool> onMode;

  @override
  Widget build(BuildContext context) {
    final km = UserPosition.kmTo(plan.location, position)!;
    final mins = byCab ? TravelEstimate.cabMinutes(km) : TravelEstimate.walkMinutes(km);
    final c = plan.category;
    return DsCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(DsRadius.sm)),
            child: Icon(byCab ? LucideIcons.car : LucideIcons.footprints, size: 19, color: c.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('~$mins min ${byCab ? 'by cab' : 'walk'}', style: DsText.label),
                Text('${km.toStringAsFixed(1)} km from where you are', style: DsText.caption),
              ],
            ),
          ),
          SizedBox(
            width: 124,
            child: DsSegmented(items: const ['Cab', 'Walk'], index: byCab ? 0 : 1, onChanged: (i) => onMode(i == 0)),
          ),
        ],
      ),
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({required this.plan, required this.detail});

  final PlanCard plan;
  final PlanDetail detail;

  @override
  Widget build(BuildContext context) {
    final c = plan.category;
    final rows = <Widget>[
      _Row(
        icon: LucideIcons.clock,
        color: DsColors.terracotta,
        title: 'Arrival',
        body: detail.arrivalNote ?? 'Arrive 10–15 minutes early so everyone starts together.',
      ),
      if (detail.dressCode case final dress?) _Row(icon: LucideIcons.shirt, color: DsColors.violet, title: 'Dress code', body: dress),
      // Only a real address earns a row: the area alone is already in the header.
      if (detail.address case final address? when address.trim().toLowerCase() != (plan.area ?? '').trim().toLowerCase())
        _Row(icon: LucideIcons.mapPin, color: DsColors.cobalt, title: 'Where', body: address),
      if (detail.menu case final menu?)
        _Row(
          icon: LucideIcons.utensilsCrossed,
          color: DsColors.terracotta,
          title: menu.name == null ? 'On the menu' : 'On the menu · ${menu.name}',
          bodyWidget: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (plan.dietary ?? menu.dietary case final d?) ...[const SizedBox(height: 6), DietaryPill(d), const SizedBox(height: 4)],
              const SizedBox(height: 6),
              MenuCourses(menu: menu, accent: c.text),
            ],
          ),
        ),
      if (detail.inclusions.isNotEmpty)
        _Row(
          icon: LucideIcons.sparkles,
          color: DsColors.emerald,
          title: 'What’s included',
          bodyWidget: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in detail.inclusions)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Icon(LucideIcons.check, size: 14, color: c.text),
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(item, style: DsText.callout)),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ];
    return DsCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Know before you go', style: DsText.title4),
          for (final r in rows) ...[const SizedBox(height: 16), r],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.color, required this.title, this.body, this.bodyWidget});

  final IconData icon;
  final Color color;
  final String title;
  final String? body;
  final Widget? bodyWidget;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(DsRadius.xs)),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: DsText.label),
              const SizedBox(height: 2),
              bodyWidget ?? Text(body ?? '', style: DsText.callout),
            ],
          ),
        ),
      ],
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.photos, required this.category});

  final List<String> photos;
  final DsCategory category;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('A taste of the experience', style: DsText.title4)),
            Text(photos.length == 1 ? '1 photo' : '${photos.length} photos', style: DsText.caption),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 124,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: photos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) => NytoPressable(
              onTap: () => _PhotoViewer.open(context, photos, i, category),
              scale: 0.96,
              child: Hero(
                tag: 'gallery-$i-${photos[i]}',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(DsRadius.md),
                  child: SizedBox(width: 184, child: DsPhoto(photos[i], category: category)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.photos, required this.initial, required this.category});

  final List<String> photos;
  final int initial;
  final DsCategory category;

  static void open(BuildContext context, List<String> photos, int index, DsCategory category) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (_, __, ___) => _PhotoViewer(photos: photos, initial: index, category: category),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(
                child: Hero(
                  tag: 'gallery-$i-${widget.photos[i]}',
                  child: AspectRatio(
                    aspectRatio: 3 / 2,
                    child: DsPhoto(widget.photos[i], fit: BoxFit.contain, category: widget.category),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            child: GlassCircle(icon: LucideIcons.x, label: 'Close', onTap: () => Navigator.pop(context)),
          ),
          Positioned(
            bottom: MediaQuery.paddingOf(context).bottom + 24,
            left: 0,
            right: 0,
            child: Center(child: DsGlassPill('${_index + 1} / ${widget.photos.length}')),
          ),
        ],
      ),
    );
  }
}

/// The three things people decide on, side by side: when, room left, price.
class _Facts extends StatelessWidget {
  const _Facts({required this.plan});

  final PlanCard plan;

  @override
  Widget build(BuildContext context) {
    final start = plan.startsAt.toLocal();
    final left = plan.spotsLeft;
    final full = left == 0;
    return DsCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Fact(label: 'When', value: ExploreFormat.time(start), sub: NytoFormat.dayDate(start)),
            ),
            VerticalDivider(width: 1, thickness: 1, color: DsColors.border),
            Expanded(
              child: _Fact(
                label: 'Spots',
                value: full ? 'Full' : '$left left',
                valueColor: full
                    ? DsColors.danger
                    : left <= 3
                    ? DsColors.amberDeep
                    : DsColors.ink,
                subWidget: _Seats(capacity: plan.capacity, taken: plan.taken),
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: DsColors.border),
            Expanded(
              child: _Fact(label: 'Price', value: ExploreFormat.price(plan), sub: plan.isFree ? 'No payment' : 'per person'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.sub, this.subWidget, this.valueColor});

  final String label;
  final String value;
  final String? sub;
  final Widget? subWidget;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label.toUpperCase(), style: DsText.eyebrow.copyWith(fontSize: 10.5, color: DsColors.faint)),
        const SizedBox(height: 6),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DsText.headline.copyWith(fontSize: 17, color: valueColor ?? DsColors.ink),
        ),
        const SizedBox(height: 5),
        subWidget ?? Text(sub ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption.copyWith(fontSize: 12)),
      ],
    );
  }
}

/// One dot per seat, filled for each one taken (up to 12 shown).
class _Seats extends StatelessWidget {
  const _Seats({required this.capacity, required this.taken});

  final int capacity;
  final int taken;

  @override
  Widget build(BuildContext context) {
    if (capacity <= 0) return const SizedBox(height: 16);
    // Dots read at a glance up to 8; beyond that they crowd the column.
    if (capacity > 8) return Text('$taken of $capacity taken', style: DsText.caption.copyWith(fontSize: 12));
    return SizedBox(
      height: 16,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < capacity; i++)
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < taken ? DsColors.terracotta : DsColors.card,
                border: Border.all(color: i < taken ? DsColors.terracotta : DsColors.borderStrong, width: 1.2),
              ),
            ),
        ],
      ),
    );
  }
}

/// How the plan is kept fair: the minimum group, and what happens if it
/// isn't reached. Words differ for free and paid plans.
class _GuaranteeCard extends StatelessWidget {
  const _GuaranteeCard({required this.plan});

  final PlanCard plan;

  @override
  Widget build(BuildContext context) {
    final confirmed = plan.crowdConfirmed;
    final need = plan.minGuests;
    final progress = need <= 0 ? 1.0 : (plan.taken / need).clamp(0.0, 1.0);
    final toGo = (need - plan.taken).clamp(0, need);
    return DsCard(
      color: DsColors.cream,
      shadow: null,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: DsColors.emeraldSoft, borderRadius: BorderRadius.circular(DsRadius.xs)),
                child: Icon(LucideIcons.shieldCheck, size: 17, color: DsColors.emeraldDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(confirmed ? 'It’s happening' : 'Goes ahead with $need+', style: DsText.label),
                    const SizedBox(height: 2),
                    Text(
                      confirmed
                          ? 'The minimum group is in.'
                          : toGo == 1
                          ? '1 more to confirm it'
                          : '$toGo more to confirm it',
                      style: DsText.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: DsColors.border,
              color: confirmed ? DsColors.emerald : DsColors.terracotta,
            ),
          ),
          const SizedBox(height: 14),
          _Bullet(
            strong: plan.isFree ? 'Bring a friend.' : 'Low-crowd refund.',
            text: plan.isFree
                ? ' It needs $need people to work, and every friend you bring helps it fill.'
                : ' If fewer than $need people have booked 4 hours before the start, you get a full refund.',
          ),
          const SizedBox(height: 8),
          _Bullet(
            strong: 'Cancel freely',
            text: plan.isFree
                ? ' up to 24 hours before, so your spot goes to someone else.'
                : ' up to 24 hours before. Late cancellations and no-shows reset your streak.',
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.strong, required this.text});

  final String strong;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: strong,
            style: DsText.callout.copyWith(fontWeight: FontWeight.w700, color: DsColors.ink),
          ),
          TextSpan(text: text, style: DsText.callout),
        ],
      ),
    );
  }
}

class _ReserveBar extends StatelessWidget {
  const _ReserveBar({required this.plan, required this.busy, required this.onReserve, this.myPass, this.onManageHosting, this.blocked});

  /// Set when the viewer hosts this plan.
  final VoidCallback? onManageHosting;

  final PlanCard plan;
  final MyPass? myPass;
  final bool busy;
  final VoidCallback onReserve;

  /// Why the viewer can't book, shown in the bar itself so it's never below the fold.
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final opens = plan.bookingOpensAt;
    final notOpen = opens != null && opens.isAfter(now);
    final full = plan.spotsLeft == 0;

    if (onManageHosting case final manage?) {
      return DsActionBar(
        leading: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.crown, size: 18, color: DsColors.violet),
                const SizedBox(width: 6),
                Text('You’re hosting', style: DsText.price.c(DsColors.violet)),
              ],
            ),
            const SizedBox(height: 2),
            Text(plan.taken == 1 ? '1 person joined' : '${plan.taken} people joined', style: DsText.micro.c(DsColors.muted)),
          ],
        ),
        action: DsButton('Manage', icon: LucideIcons.settings2, style: DsButtonStyle.ink, size: DsButtonSize.md, onTap: manage),
      );
    }

    final mine = myPass;
    if (mine != null) {
      return DsActionBar(
        leading: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.circleCheck, size: 18, color: DsColors.emerald),
                const SizedBox(width: 6),
                Text('You’re going', style: DsText.price.c(DsColors.emeraldDeep)),
              ],
            ),
            const SizedBox(height: 2),
            Text(mine.seats == 1 ? '1 spot booked' : '${mine.seats} spots booked', style: DsText.micro.c(DsColors.muted)),
          ],
        ),
        action: DsButton(
          'View pass',
          icon: LucideIcons.qrCode,
          style: DsButtonStyle.ink,
          size: DsButtonSize.md,
          onTap: mine.code == null
              ? null
              : () => showPassQr(
                  context,
                  pass: EntryPass(code: mine.code!, seats: mine.seats, checkedIn: false),
                  title: plan.title,
                  when: plan.startsAt,
                ),
        ),
      );
    }

    if (blocked case final why?) {
      return DsActionBar(
        leading: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: DsColors.violetSoft, shape: BoxShape.circle),
              child: const Icon(LucideIcons.lock, size: 16, color: DsColors.violet),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(why, style: DsText.label),
                  const SizedBox(height: 2),
                  Text('A women-led table, hosted by women for women.', maxLines: 2, style: DsText.micro.c(DsColors.muted)),
                ],
              ),
            ),
          ],
        ),
        action: DsButton(
          'Share',
          icon: LucideIcons.share2,
          style: DsButtonStyle.outline,
          size: DsButtonSize.md,
          onTap: () => SharePlus.instance.share(ShareParams(text: '${plan.title} on NYTO')),
        ),
      );
    }

    final String label;
    VoidCallback? action = onReserve;
    if (notOpen) {
      label = ExploreFormat.opensIn(opens, now);
      action = null;
    } else if (full) {
      label = 'Fully booked';
      action = null;
    } else {
      label = plan.isFree ? 'Request to join' : 'Reserve';
    }

    return DsActionBar(
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (plan.isFree)
            Text('Free', style: DsText.price.c(DsColors.emerald))
          else
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: ExploreFormat.price(plan), style: DsText.price),
                  TextSpan(text: ' / ${ExploreFormat.unit(plan)}', style: DsText.caption),
                ],
              ),
            ),
          const SizedBox(height: 2),
          Text(
            plan.isFree ? 'Book seats together in chat' : '${ExploreFormat.spotsLeft(plan)} · + 5% GST',
            style: DsText.micro.c(DsColors.emeraldDeep),
          ),
        ],
      ),
      action: DsButton(label, style: DsButtonStyle.brand, size: DsButtonSize.md, loading: busy, onTap: action),
    );
  }
}

/// "Hosted at The Glasshouse Kitchen": opens the venue's own page.
class _HostedAtCard extends StatelessWidget {
  const _HostedAtCard({required this.plan, required this.venue, required this.onOpen});

  final PlanCard plan;
  final PlanVenue venue;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Hosted at ${venue.name}. Open the venue',
      child: DsCard(
        onTap: onOpen,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(DsRadius.sm),
              child: SizedBox(width: 52, height: 52, child: DsPhoto(plan.photo, category: plan.category)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('HOSTED AT', style: DsText.eyebrow.c(DsColors.muted).copyWith(fontSize: 10.5)),
                  const SizedBox(height: 2),
                  Text(venue.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label.c(DsColors.ink)),
                  Text(
                    [venue.area, 'Menu & more plans'].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.caption,
                  ),
                ],
              ),
            ),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: plan.category.soft, shape: BoxShape.circle),
              child: Icon(LucideIcons.chevronRight, size: 18, color: plan.category.text),
            ),
          ],
        ),
      ),
    );
  }
}
