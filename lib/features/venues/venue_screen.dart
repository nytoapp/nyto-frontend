import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/core/widgets/nyto_status_bar_veil.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';
import 'package:nyto_app/features/explore/widgets/plan_cards.dart';
import 'package:nyto_app/features/explore/widgets/plan_food.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// A venue's own page: who they are, what they serve, and what they host next.
/// Reached from "Hosted at" on any plan at that venue.
class VenueScreen extends StatefulWidget {
  const VenueScreen({super.key, required this.venue, this.photo});

  /// What the plan already knows, so the header paints before the page loads.
  final PlanVenue venue;
  final String? photo;

  static Future<void> open(BuildContext context, PlanVenue venue, {String? photo}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => VenueScreen(venue: venue, photo: photo),
    ),
  );

  @override
  State<VenueScreen> createState() => _VenueScreenState();
}

class _VenueScreenState extends State<VenueScreen> {
  VenuePage? _page;
  String? _error;
  Position? _position;

  @override
  void initState() {
    super.initState();
    _load();
    UserPosition.lastKnown().then((p) {
      if (mounted && p != null) setState(() => _position = p);
    });
  }

  Future<void> _load() async {
    try {
      final page = await exploreRepository.venue(widget.venue.id);
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'This place didn’t load. Pull down to try again.');
    }
  }

  /// Within the city only: "502 km" from another city helps nobody.
  double? get _km {
    return UserPosition.kmTo(_page?.location, _position);
  }

  void _directions() {
    final p = _page;
    if (p == null) return;
    HapticFeedback.selectionClick();
    final loc = p.location;
    final uri = loc != null
        ? Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${loc.lat},${loc.lng}'})
        : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${p.name}, ${p.address}, ${p.city}'});
    launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _share() {
    final p = _page;
    final name = p?.name ?? widget.venue.name;
    SharePlus.instance.share(ShareParams(text: '$name · ${p?.place ?? widget.venue.area ?? 'Hyderabad'}\nFind their plans on NYTO.'));
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    final top = MediaQuery.paddingOf(context).top;
    var i = 0;
    Widget reveal(Widget w) => MediaQuery.disableAnimationsOf(context) ? w : NytoReveal(index: i++, child: w);

    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: DsSystemUi.onPhoto,
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: NytoStatusBarOptOut(
            child: RefreshIndicator(
              color: DsColors.terracotta,
              edgeOffset: top,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  _Header(
                    name: p?.name ?? widget.venue.name,
                    place: p?.place ?? widget.venue.area ?? 'Hyderabad',
                    cuisine: p?.cuisine,
                    photo: p?.photoUrls.firstOrNull ?? widget.photo,
                    curated: p?.curated ?? false,
                    onShare: _share,
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 18, DsSpace.gutter, 40),
                    sliver: SliverList.list(
                      children: [
                        if (p == null && _error == null) ...[
                          const DsSkeleton(height: 84, radius: DsRadius.lg),
                          const SizedBox(height: 16),
                          const DsSkeleton(height: 220, radius: DsRadius.lg),
                        ] else if (p == null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(_error!, style: DsText.callout),
                          )
                        else ...[
                          reveal(_Stats(page: p, km: _km)),
                          const SizedBox(height: 14),
                          reveal(_WhereCard(page: p, km: _km, onDirections: _directions)),
                          if (p.about case final about?) ...[
                            const SizedBox(height: 22),
                            reveal(Text(about, style: DsText.body.c(DsColors.ink))),
                          ],
                          if (p.menus.isNotEmpty) ...[
                            const SizedBox(height: 30),
                            reveal(_SectionTitle(title: 'On the menu', count: p.menus.length > 1 ? p.menus.length : null)),
                            const SizedBox(height: 12),
                            for (final m in p.menus) ...[reveal(_MenuCard(menu: m)), const SizedBox(height: 12)],
                          ],
                          const SizedBox(height: 26),
                          reveal(_SectionTitle(title: 'Plans here', count: p.upcoming.isEmpty ? null : p.upcoming.length)),
                          const SizedBox(height: 12),
                          if (p.upcoming.isEmpty)
                            reveal(const _NoPlans())
                          else
                            for (final plan in p.upcoming) ...[
                              reveal(
                                EditorialPlanCard(
                                  plan: plan,
                                  position: _position,
                                  onOpen: () => Navigator.of(context).push(PlanDetailScreen.route(plan, position: _position)),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.place,
    required this.cuisine,
    required this.photo,
    required this.curated,
    required this.onShare,
  });

  final String name;
  final String place;
  final String? cuisine;
  final String? photo;
  final bool curated;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: 300,
      backgroundColor: const Color(0xFF14110F),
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
        title: CollapsedTitle(name),
        background: Stack(
          fit: StackFit.expand,
          children: [
            DsPhoto(photo, category: DsCategory.dining),
            const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photoHeader)),
            Positioned(
              left: DsSpace.gutter,
              right: DsSpace.gutter,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [if (curated) const DsGlassPill('★ NYTO partner venue'), if (cuisine case final c?) DsGlassPill(c)],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: (name.length > 24 ? DsText.title2 : DsText.title1).c(Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(LucideIcons.mapPin, size: 14, color: Colors.white70),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          place,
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

/// Three facts in one strip: what's on, track record, and how far.
class _Stats extends StatelessWidget {
  const _Stats({required this.page, required this.km});

  final VenuePage page;
  final double? km;

  @override
  Widget build(BuildContext context) {
    final cells = <(String, String)>[
      ('${page.upcoming.length}', page.upcoming.length == 1 ? 'Plan coming up' : 'Plans coming up'),
      // A new venue reads as new, not as "0 hosted".
      page.pastCount > 0 ? ('${page.pastCount}', 'Hosted on NYTO') : ('New', 'On NYTO'),
      if (km != null) (km! < 1 ? '${(km! * 1000).round()} m' : '${km!.toStringAsFixed(1)} km', 'From you'),
    ];
    return DsCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) Container(width: 1, height: 34, color: DsColors.border),
            Expanded(
              child: Column(
                children: [
                  Text(cells[i].$1, style: DsText.title3.c(DsColors.ink)),
                  const SizedBox(height: 2),
                  Text(cells[i].$2, style: DsText.caption, textAlign: TextAlign.center),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WhereCard extends StatelessWidget {
  const _WhereCard({required this.page, required this.km, required this.onDirections});

  final VenuePage page;
  final double? km;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final mins = km == null ? null : TravelEstimate.cabMinutes(km!);
    return DsCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: DsCategory.dining.soft, borderRadius: BorderRadius.circular(DsRadius.sm)),
            child: Icon(LucideIcons.mapPin, size: 19, color: DsCategory.dining.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(page.address.isEmpty ? page.place : page.address, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.label),
                Text(
                  mins != null ? '~$mins min by cab' : (page.area != null && page.address.contains(page.area!) ? page.city : page.place),
                  style: DsText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          DsButton('Directions', icon: LucideIcons.navigation, size: DsButtonSize.sm, onTap: onDirections),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(title, style: DsText.title3.c(DsColors.ink)),
        if (count != null) ...[const SizedBox(width: 8), Text('$count', style: DsText.label.c(DsColors.muted))],
      ],
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.menu});

  final PlanMenu menu;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(menu.name ?? 'Menu', style: DsText.title4.c(DsColors.ink))),
              if (menu.dietary case final d?) DietaryPill(d),
            ],
          ),
          if (menu.costPerHead case final cost?) ...[
            const SizedBox(height: 2),
            Text('${NytoFormat.inr(cost)} a person', style: DsText.caption),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: DsColors.border),
          const SizedBox(height: 12),
          MenuCourses(menu: menu, accent: DsColors.terracotta),
        ],
      ),
    );
  }
}

class _NoPlans extends StatelessWidget {
  const _NoPlans();

  @override
  Widget build(BuildContext context) {
    return DsCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(LucideIcons.calendarClock, size: 22, color: DsColors.muted),
          const SizedBox(width: 12),
          Expanded(child: Text('Nothing on the calendar here right now. New plans show up here first.', style: DsText.callout)),
        ],
      ),
    );
  }
}
