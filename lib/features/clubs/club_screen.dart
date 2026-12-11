import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';

/// A club's public page: cover, stats, follow, latest news, the next plan
/// and photos from past outings.
class ClubScreen extends StatefulWidget {
  const ClubScreen({super.key, required this.idOrSlug, this.preview, this.repository});

  final String idOrSlug;

  /// Directory row shown in the header while the full page loads.
  final ClubSummary? preview;
  final ClubsRepository? repository;

  static Future<void> open(BuildContext context, String idOrSlug, {ClubSummary? preview}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ClubScreen(idOrSlug: idOrSlug, preview: preview),
    ),
  );

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  late final ClubsRepository _repo = widget.repository ?? clubsRepository;
  ClubProfile? _club;
  Object? _error;
  bool _following = false;
  int _followers = 0;
  bool _followBusy = false;
  bool _openingPlan = false;

  @override
  void initState() {
    super.initState();
    if (widget.preview case final p?) {
      _following = p.following;
      _followers = p.followers;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final club = await _repo.profile(widget.idOrSlug);
      if (!mounted) return;
      setState(() {
        _club = club;
        _following = club.summary.following;
        _followers = club.stats.followers;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Optimistic: flips at once, rolls back if the server refuses.
  Future<void> _toggleFollow() async {
    final club = _club;
    if (club == null || _followBusy) return;
    final next = !_following;
    HapticFeedback.selectionClick();
    setState(() {
      _followBusy = true;
      _following = next;
      _followers += next ? 1 : -1;
    });
    try {
      final count = await _repo.setFollowing(club.summary.id, follow: next);
      if (mounted) setState(() => _followers = count);
      if (mounted && next) showDsToast(context, 'Following ${club.summary.name}', icon: LucideIcons.bellRing);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _following = !next;
        _followers += next ? -1 : 1;
      });
      showDsToast(context, e is ApiException ? e.message : 'Couldn’t update. Try again.', icon: LucideIcons.wifiOff);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _openNextPlan(ClubNextPlan plan) async {
    if (_openingPlan) return;
    setState(() => _openingPlan = true);
    try {
      final detail = await exploreRepository.detail(PlanSource.meetup, plan.id);
      if (mounted) await Navigator.of(context).push(PlanDetailScreen.route(detail.card));
    } catch (_) {
      if (mounted) showDsToast(context, 'This plan isn’t available any more.', icon: LucideIcons.calendarX);
    } finally {
      if (mounted) setState(() => _openingPlan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _club?.summary ?? widget.preview;
    final scaffold = Scaffold(
      backgroundColor: DsColors.canvas,
      body: RefreshIndicator(
        color: DsColors.terracotta,
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            _ClubHero(summary: summary),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(DsSpace.gutter, 20, DsSpace.gutter, 40),
              sliver: SliverList.list(children: _body(summary)),
            ),
          ],
        ),
      ),
    );
    return Theme(data: DsTheme.of(Theme.of(context)), child: scaffold);
  }

  List<Widget> _body(ClubSummary? summary) {
    final club = _club;
    if (club == null && _error != null) {
      return [
        const SizedBox(height: 40),
        Icon(LucideIcons.cloudOff, size: 36, color: DsColors.faint),
        const SizedBox(height: 12),
        Text('Couldn’t load this club', textAlign: TextAlign.center, style: DsText.title4),
        const SizedBox(height: 16),
        Center(
          child: DsButton('Try again', style: DsButtonStyle.outline, size: DsButtonSize.md, onTap: _load),
        ),
      ];
    }
    if (club == null) {
      return const [
        DsSkeleton(height: 64, radius: DsRadius.md),
        SizedBox(height: 16),
        DsSkeleton(height: 48, radius: DsRadius.pill),
        SizedBox(height: 24),
        DsSkeleton(height: 120, radius: DsRadius.lg),
      ];
    }
    return [
      _StatsRow(followers: _followers, outings: club.stats.outingsHosted, showUpPct: club.stats.showUpPct),
      const SizedBox(height: 16),
      DsButton(
        _following ? 'Following' : 'Follow club',
        icon: _following ? LucideIcons.check : LucideIcons.plus,
        style: _following ? DsButtonStyle.outline : DsButtonStyle.club,
        expand: true,
        onTap: _followBusy ? null : _toggleFollow,
      ),
      if (club.description case final d?) ...[
        const SizedBox(height: 24),
        Text('ABOUT', style: DsText.eyebrow.c(DsColors.muted)),
        const SizedBox(height: 8),
        Text(d, style: DsText.body.c(DsColors.ink2)),
      ],
      if (club.latestUpdate case final update?) ...[const SizedBox(height: 24), _LatestUpdate(body: update, at: club.latestUpdateAt)],
      const SizedBox(height: 28),
      const DsSectionHeader(eyebrow: 'NEXT UP', title: 'Their next plan', eyebrowColor: DsColors.violet),
      const SizedBox(height: 12),
      if (club.nextPlan case final plan?)
        _NextPlanCard(plan: plan, category: DsCategory.parse(summary?.category), loading: _openingPlan, onTap: () => _openNextPlan(plan))
      else
        DsCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(LucideIcons.calendarClock, color: DsColors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _following ? 'Nothing scheduled yet. You’ll hear first when they post.' : 'Nothing scheduled yet. Follow to hear first.',
                  style: DsText.callout,
                ),
              ),
            ],
          ),
        ),
      if (club.gallery.isNotEmpty) ...[
        const SizedBox(height: 28),
        const DsSectionHeader(eyebrow: 'MEMORIES', title: 'From past outings', eyebrowColor: DsColors.terracotta),
        const SizedBox(height: 12),
        _Gallery(urls: club.gallery, category: DsCategory.parse(summary?.category)),
      ],
    ];
  }
}

class _ClubHero extends StatelessWidget {
  const _ClubHero({required this.summary});

  final ClubSummary? summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final category = DsCategory.parse(s?.category);
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: 280,
      backgroundColor: DsColors.ink,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leadingWidth: 60,
      leading: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: GlassCircle(icon: LucideIcons.arrowLeft, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
      ),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        centerTitle: true,
        title: CollapsedTitle(s?.name ?? ''),
        background: Stack(
          fit: StackFit.expand,
          children: [
            DsPhoto(s?.coverImageUrl ?? category.fallbackPhoto, category: category),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0x0D000000), Color(0xE6000000)],
                  stops: [0, 0.4, 1],
                ),
              ),
            ),
            if (s != null)
              Positioned(
                left: DsSpace.gutter,
                right: DsSpace.gutter,
                bottom: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DsBadge(
                      s.verified ? 'Verified club' : 'Club',
                      color: category.color,
                      icon: s.verified ? LucideIcons.badgeCheck : LucideIcons.users,
                    ),
                    const SizedBox(height: 10),
                    Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.title1.c(Colors.white)),
                    if (s.tagline case final t?) ...[
                      const SizedBox(height: 4),
                      Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.callout.c(Colors.white.withValues(alpha: 0.85))),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.followers, required this.outings, required this.showUpPct});

  final int followers;
  final int outings;
  final int? showUpPct;

  @override
  Widget build(BuildContext context) {
    Widget tile(String value, String label) => Expanded(
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(value, key: ValueKey(value), style: DsText.figure),
          ),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: DsText.caption),
        ],
      ),
    );
    Widget divider() => Container(width: 1, height: 36, color: DsColors.border);
    return DsCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Row(
        children: [
          tile('$followers', followers == 1 ? 'Follower' : 'Followers'),
          divider(),
          tile('$outings', outings == 1 ? 'Outing hosted' : 'Outings hosted'),
          divider(),
          tile(showUpPct == null ? 'New' : '$showUpPct%', 'Show-up rate'),
        ],
      ),
    );
  }
}

class _LatestUpdate extends StatelessWidget {
  const _LatestUpdate({required this.body, required this.at});

  final String body;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(DsRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.megaphone, size: 16, color: DsColors.violet),
              const SizedBox(width: 8),
              Text('LATEST UPDATE', style: DsText.eyebrow.c(DsColors.violet)),
              const Spacer(),
              if (at case final t?) Text(NytoFormat.dayDate(t), style: DsText.micro.c(DsColors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          Text(body, style: DsText.body.c(DsColors.ink)),
        ],
      ),
    );
  }
}

class _NextPlanCard extends StatelessWidget {
  const _NextPlanCard({required this.plan, required this.category, required this.loading, required this.onTap});

  final ClubNextPlan plan;
  final DsCategory category;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      onTap: loading ? null : onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(DsRadius.md),
            child: SizedBox(width: 76, height: 76, child: DsPhoto(plan.coverImageUrl ?? category.fallbackPhoto, category: category)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ExploreFormat.when(plan.startsAt), style: DsText.micro.c(category.text)),
                const SizedBox(height: 4),
                Text(plan.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.label),
                const SizedBox(height: 4),
                Text(
                  '${plan.venueName} · ${plan.price == 0 ? 'Free' : NytoFormat.inr(plan.price)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DsText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          loading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.urls, required this.category});

  final List<String> urls;
  final DsCategory category;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: urls.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
      itemBuilder: (context, i) => ClipRRect(
        borderRadius: BorderRadius.circular(DsRadius.sm),
        child: NytoPressable(
          scale: 0.96,
          onTap: () => showDialog<void>(
            context: context,
            barrierColor: Colors.black87,
            builder: (ctx) => GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: InteractiveViewer(
                child: Center(
                  child: DsPhoto(urls[i], fit: BoxFit.contain, category: category),
                ),
              ),
            ),
          ),
          child: DsPhoto(urls[i], category: category),
        ),
      ),
    );
  }
}
