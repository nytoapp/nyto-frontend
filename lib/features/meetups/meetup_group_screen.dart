import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_detail_screen.dart';
import 'package:nyto_app/features/meetups/meetups_lane_tab.dart'
    show MeetupCard;

class MeetupGroupScreen extends StatefulWidget {
  const MeetupGroupScreen({
    super.key,
    required this.groupId,
    this.fromMeetupId,
  });

  final String groupId;

  /// Set when opened from that meetup: tapping it goes back instead of
  /// stacking another copy.
  final String? fromMeetupId;

  @override
  State<MeetupGroupScreen> createState() => _MeetupGroupScreenState();
}

class _MeetupGroupScreenState extends State<MeetupGroupScreen> {
  MeetupGroupSummary? _group;
  List<Meetup> _meetups = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await meetupsApi.getGroup(widget.groupId);
      final g = res['group'];
      final m = res['meetups'];
      if (!mounted) return;
      setState(() {
        _group = g is Map<String, dynamic>
            ? MeetupGroupSummary.fromJson(g)
            : null;
        _meetups = m is List
            ? (m.whereType<Map<String, dynamic>>().map(Meetup.fromJson).toList()
                ..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
            : const [];
        _error = _group == null ? 'This group is no longer available.' : null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (_group == null) _error = e.message;
        _loading = false;
      });
      if (quiet && _group != null) {
        showNytoToast(context, e.message, error: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (_group == null) {
          _error =
              'We couldn’t reach NYTO. Check your connection and try again.';
        }
        _loading = false;
      });
    }
  }

  Future<void> _toggleJoin() async {
    final group = _group;
    if (group == null || _busy) return;
    final leaving = group.joined;
    setState(() => _busy = true);
    try {
      if (leaving) {
        await meetupsApi.leaveGroup(group.id);
      } else {
        await meetupsApi.joinGroup(group.id);
      }
      await _load(quiet: true);
      if (!mounted) return;
      if (!leaving) HapticFeedback.mediumImpact();
      showNytoToast(
        context,
        leaving ? 'You left ${group.name}.' : 'You joined ${group.name}.',
      );
    } on ApiException catch (e) {
      if (mounted) showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showNytoToast(
          context,
          'We couldn’t reach NYTO. Check your connection and try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openMeetup(Meetup m) async {
    if (widget.fromMeetupId == m.id) {
      Navigator.of(context).pop();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeetupDetailScreen(meetupId: m.id, fromGroupId: widget.groupId),
      ),
    );
    if (mounted) await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final group = _group;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(NytoSpace.sm, NytoSpace.xxs, 0, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: NytoBackButton(),
                ),
              ),
              Expanded(
                child: _loading && group == null
                    ? const _GroupSkeleton()
                    : group == null
                    ? Center(
                        child: NytoEmptyState(
                          icon: Icons.diversity_3_rounded,
                          title: 'Couldn’t open this group',
                          message:
                              _error ?? 'This group is no longer available.',
                          actionLabel: 'Try again',
                          onAction: _load,
                        ),
                      )
                    : _body(group),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(MeetupGroupSummary group) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    Widget reveal(int i, Widget child) =>
        reduce ? child : NytoReveal(index: i, child: child);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final description = group.description?.trim() ?? '';

    return RefreshIndicator(
      color: NytoColors.cta,
      backgroundColor: NytoColors.surfaceElevated,
      onRefresh: () => _load(quiet: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              NytoSpace.gutter,
              NytoSpace.sm,
              NytoSpace.gutter,
              0,
            ),
            sliver: SliverList.list(
              children: [
                reveal(0, _GroupHero(group: group, upcoming: _meetups.length)),
                const SizedBox(height: NytoSpace.xl),
                if (description.isNotEmpty) ...[
                  reveal(1, Text(description, style: NytoText.body)),
                  const SizedBox(height: NytoSpace.lg),
                ],
                if (group.interests.isNotEmpty) ...[
                  reveal(
                    2,
                    Semantics(
                      label: 'Interests: ${group.interests.join(', ')}',
                      excludeSemantics: true,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final interest in group.interests)
                            NytoTag(interest, tone: NytoTagTone.outline),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.xl),
                ],
                reveal(
                  3,
                  _MembershipCard(
                    group: group,
                    busy: _busy,
                    onToggle: _toggleJoin,
                  ),
                ),
                const SizedBox(height: NytoSpace.section),
                reveal(
                  4,
                  NytoSectionHeader(
                    title: 'Upcoming meetups',
                    subtitle: _meetups.isEmpty
                        ? null
                        : _meetups.length == 1
                        ? '1 coming up'
                        : '${_meetups.length} coming up',
                  ),
                ),
                const SizedBox(height: NytoSpace.sm),
              ],
            ),
          ),
          if (_meetups.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
              sliver: SliverToBoxAdapter(
                child: reveal(
                  5,
                  NytoCard(
                    flat: true,
                    padding: const EdgeInsets.all(NytoSpace.lg),
                    child: Row(
                      children: [
                        const NytoIconTile(
                          icon: Icons.event_outlined,
                          accent: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nothing scheduled yet',
                                style: NytoText.bodyStrong,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'New meetups from this group will show up here.',
                                style: NytoText.footnote,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
              sliver: SliverList.separated(
                itemCount: _meetups.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: NytoSpace.sm),
                itemBuilder: (_, i) => reveal(
                  5 + i,
                  MeetupCard(
                    meetup: _meetups[i],
                    onTap: () => _openMeetup(_meetups[i]),
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(height: NytoSpace.section + bottom),
          ),
        ],
      ),
    );
  }
}

class _GroupHero extends StatelessWidget {
  const _GroupHero({required this.group, required this.upcoming});

  final MeetupGroupSummary group;
  final int upcoming;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final initial = g.name.isNotEmpty ? g.name[0].toUpperCase() : 'G';
    final members = g.memberCount == 1
        ? '1 member'
        : '${g.memberCount} members';
    final next = upcoming == 0
        ? 'No meetups scheduled'
        : upcoming == 1
        ? '1 upcoming meetup'
        : '$upcoming upcoming meetups';
    final dim = Colors.white.withValues(alpha: 0.74);

    return Container(
      decoration: BoxDecoration(
        gradient: NytoGradients.cinematic,
        borderRadius: BorderRadius.circular(NytoRadius.hero),
        boxShadow: NytoShadow.hero,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NytoRadius.hero),
        child: Stack(
          children: [
            Positioned(
              top: -80,
              right: -60,
              child: IgnorePointer(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        NytoColors.ctaSoft.withValues(alpha: 0.35),
                        NytoColors.ctaSoft.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(NytoSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(
                              NytoRadius.input,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            initial,
                            style: NytoText.title1.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (g.joined)
                        const NytoTag(
                          'Member',
                          tone: NytoTagTone.onDark,
                          icon: Icons.check_rounded,
                        ),
                    ],
                  ),
                  const SizedBox(height: NytoSpace.xl),
                  Text(
                    'GROUP · ${g.city.toUpperCase()}',
                    style: NytoText.eyebrow.copyWith(color: dim),
                  ),
                  const SizedBox(height: NytoSpace.xs),
                  Semantics(
                    header: true,
                    child: Text(
                      g.name,
                      style: NytoText.title1.copyWith(color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: NytoSpace.sm),
                  Text(
                    '$members · $next',
                    style: NytoText.footnote.copyWith(color: dim),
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

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({
    required this.group,
    required this.busy,
    required this.onToggle,
  });

  final MeetupGroupSummary group;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final joined = group.joined;
    return NytoCard(
      color: joined ? NytoColors.ctaTint : null,
      flat: joined,
      padding: const EdgeInsets.all(NytoSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                joined ? Icons.check_circle_rounded : Icons.group_add_outlined,
                size: 22,
                color: joined ? NytoColors.cta : NytoColors.headline,
              ),
              const SizedBox(width: NytoSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      joined ? 'You’re a member' : 'Join the group',
                      style: NytoText.bodyStrong.copyWith(
                        color: joined
                            ? NytoColors.ctaDeep
                            : NytoColors.headline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      joined
                          ? 'You’ll see this group in your list. Register for each meetup you want to go to.'
                          : 'Joining keeps the group close. It doesn’t reserve a spot — you register for each meetup.',
                      style: NytoText.footnote.copyWith(
                        fontWeight: FontWeight.w400,
                        color: joined ? NytoColors.ctaDeep : NytoColors.subtext,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: NytoSpace.md),
          joined
              ? NytoButton.secondary(
                  label: 'Leave group',
                  size: NytoButtonSize.medium,
                  loading: busy,
                  onPressed: onToggle,
                )
              : NytoButton(
                  label: 'Join group',
                  icon: Icons.add_rounded,
                  size: NytoButtonSize.medium,
                  loading: busy,
                  onPressed: onToggle,
                ),
        ],
      ),
    );
  }
}

class _GroupSkeleton extends StatelessWidget {
  const _GroupSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading group',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.sm,
          NytoSpace.gutter,
          0,
        ),
        children: const [
          NytoSkeleton(height: 220, radius: NytoRadius.hero),
          SizedBox(height: NytoSpace.xl),
          NytoSkeleton(height: 14),
          SizedBox(height: NytoSpace.xs),
          NytoSkeleton(height: 14, width: 220),
          SizedBox(height: NytoSpace.xl),
          NytoSkeleton(height: 130, radius: NytoRadius.card),
          SizedBox(height: NytoSpace.section),
          NytoSkeleton(height: 98, radius: NytoRadius.card),
          SizedBox(height: NytoSpace.sm),
          NytoSkeleton(height: 98, radius: NytoRadius.card),
        ],
      ),
    );
  }
}
