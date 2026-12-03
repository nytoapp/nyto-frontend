import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_detail_screen.dart';
import 'package:nyto_app/features/meetups/meetup_group_screen.dart';

enum MeetupsFilter { all, free, paid, groups }

/// Home → Meetups lane. Shares [header] with the Tables lane.
class MeetupsLaneTab extends StatefulWidget {
  const MeetupsLaneTab({super.key, required this.header});

  final Widget header;

  @override
  State<MeetupsLaneTab> createState() => _MeetupsLaneTabState();
}

class _MeetupsLaneTabState extends State<MeetupsLaneTab> {
  MeetupsFilter _filter = MeetupsFilter.all;
  bool _loading = true;
  String? _error;
  List<Meetup> _meetups = const [];
  List<MeetupGroupSummary> _groups = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final kind = switch (_filter) {
        MeetupsFilter.free => 'FREE',
        MeetupsFilter.paid => 'PAID',
        _ => null,
      };
      final meetupRows = _filter == MeetupsFilter.groups
          ? <Map<String, dynamic>>[]
          : await meetupsApi.list(kind: kind);
      final groupRows = await meetupsApi.listGroups();
      if (!mounted) return;
      setState(() {
        _meetups = meetupRows.map(Meetup.fromJson).toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
        _groups = groupRows.map(MeetupGroupSummary.fromJson).toList();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'We couldn’t reach NYTO. Check your connection and try again.';
        _loading = false;
      });
    }
  }

  void _openMeetup(Meetup m) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MeetupDetailScreen(meetupId: m.id)),
    );
  }

  void _openGroup(MeetupGroupSummary g) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MeetupGroupScreen(groupId: g.id)),
    );
  }

  static const _pad = EdgeInsets.symmetric(horizontal: NytoSpace.gutter);
  static const _navClearance = 112.0;

  @override
  Widget build(BuildContext context) {
    final showGroups = _filter == MeetupsFilter.groups;
    final isEmpty = showGroups ? _groups.isEmpty : _meetups.isEmpty;

    return RefreshIndicator(
      color: NytoColors.cta,
      backgroundColor: NytoColors.surfaceElevated,
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(child: widget.header),
          const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.md)),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: _pad,
                itemCount: MeetupsFilter.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: NytoSpace.xs),
                itemBuilder: (_, i) {
                  final f = MeetupsFilter.values[i];
                  return NytoChip(
                    label: switch (f) {
                      MeetupsFilter.all => 'All meetups',
                      MeetupsFilter.free => 'Free',
                      MeetupsFilter.paid => 'Paid',
                      MeetupsFilter.groups => 'Groups',
                    },
                    icon: f == MeetupsFilter.groups ? Icons.diversity_3_rounded : null,
                    selected: _filter == f,
                    onTap: () {
                      if (_filter == f) return;
                      setState(() => _filter = f);
                      _load();
                    },
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.xl)),
          if (_loading)
            SliverPadding(
              padding: _pad,
              sliver: SliverList.separated(
                itemCount: 3,
                separatorBuilder: (_, __) => const SizedBox(height: NytoSpace.sm),
                itemBuilder: (_, __) =>
                    const NytoSkeleton(height: 132, radius: NytoRadius.card),
              ),
            )
          else if (_error != null || isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: _navClearance),
                child: Center(
                  child: _error != null
                      ? NytoEmptyState(
                          icon: Icons.wifi_off_rounded,
                          title: 'Couldn’t load meetups',
                          message: _error!,
                          actionLabel: 'Try again',
                          onAction: _load,
                        )
                      : NytoEmptyState(
                          icon: showGroups
                              ? Icons.diversity_3_rounded
                              : Icons.groups_rounded,
                          title: showGroups ? 'No groups yet' : 'No meetups right now',
                          message: showGroups
                              ? 'Groups appear here as NYTO opens them in Hyderabad.'
                              : 'New meetups are published by groups every week. Pull down to refresh.',
                        ),
                ),
              ),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: _pad,
                child: NytoSectionHeader(
                  title: showGroups ? 'Groups' : 'Upcoming meetups',
                  subtitle: showGroups
                      ? 'Interest crowds that run meetups. Join to hear first.'
                      : 'Bigger, interest-led gatherings. Up to 30 people.',
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: NytoSpace.sm)),
            SliverPadding(
              padding: _pad,
              sliver: showGroups
                  ? SliverList.separated(
                      itemCount: _groups.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: NytoSpace.sm),
                      itemBuilder: (_, i) => NytoReveal(
                        index: i,
                        child: MeetupGroupCard(
                          group: _groups[i],
                          onTap: () => _openGroup(_groups[i]),
                        ),
                      ),
                    )
                  : SliverList.separated(
                      itemCount: _meetups.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: NytoSpace.sm),
                      itemBuilder: (_, i) => NytoReveal(
                        index: i,
                        child: MeetupCard(
                          meetup: _meetups[i],
                          onTap: () => _openMeetup(_meetups[i]),
                        ),
                      ),
                    ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: _navClearance)),
          ],
        ],
      ),
    );
  }
}

/// "7:30 PM" in local time.
String _clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

class MeetupCard extends StatelessWidget {
  const MeetupCard({super.key, required this.meetup, required this.onTap});

  final Meetup meetup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final start = m.startsAt.toLocal();
    final price = m.isFree ? 'Free' : NytoFormat.inr(m.pricing.total);
    final spots = m.isFull
        ? 'Full'
        : m.seatsLeft == 1
            ? '1 spot left'
            : '${m.seatsLeft} spots left';

    return Semantics(
      button: true,
      label: '${m.title}. ${m.groupName ?? ''}. '
          '${NytoFormat.dayDate(start)} at ${_clock(start)}. ${m.publicLocation}. '
          '$price. $spots.${m.iAmIn ? ' You are in.' : ''}',
      excludeSemantics: true,
      child: NytoCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 58,
              height: 70,
              decoration: BoxDecoration(
                color: NytoColors.surfaceSoft,
                borderRadius: BorderRadius.circular(NytoRadius.input),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    NytoFormat.weekdayShort(start).toUpperCase(),
                    style: NytoText.eyebrow.copyWith(
                      fontSize: 10,
                      letterSpacing: 1.2,
                      color: NytoColors.cta,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('${start.day}', style: NytoText.title2.copyWith(fontSize: 24, height: 1)),
                  const SizedBox(height: 2),
                  Text(
                    NytoFormat.monthShort(start).toUpperCase(),
                    style: NytoText.eyebrow.copyWith(fontSize: 10, letterSpacing: 1),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (m.groupName != null && m.groupName!.isNotEmpty) ...[
                    Text(
                      m.groupName!.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.eyebrow.copyWith(fontSize: 10.5),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    m.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.headline.copyWith(fontSize: 16),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_clock(start)} · ${m.publicLocation}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.footnote,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (m.iAmIn)
                        const NytoTag(
                          'You’re in',
                          tone: NytoTagTone.accent,
                          icon: Icons.check_rounded,
                          dense: true,
                        ),
                      NytoTag(price, tone: NytoTagTone.neutral, dense: true),
                      NytoTag(
                        spots,
                        tone: NytoTagTone.outline,
                        dense: true,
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

class MeetupGroupCard extends StatelessWidget {
  const MeetupGroupCard({super.key, required this.group, required this.onTap});

  final MeetupGroupSummary group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final initial = g.name.isNotEmpty ? g.name[0].toUpperCase() : 'G';
    final members = g.memberCount == 1 ? '1 member' : '${g.memberCount} members';
    return Semantics(
      button: true,
      label: '${g.name}. $members.${g.joined ? ' Joined.' : ''}',
      excludeSemantics: true,
      child: NytoCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: NytoGradients.cinematic,
                borderRadius: BorderRadius.circular(NytoRadius.input),
              ),
              child: Text(
                initial,
                style: NytoText.title2.copyWith(color: Colors.white, fontSize: 24),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.headline.copyWith(fontSize: 16),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    g.description?.isNotEmpty == true
                        ? g.description!
                        : '$members · ${g.city}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NytoText.footnote,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (g.joined) ...[
                        const NytoTag(
                          'Joined',
                          tone: NytoTagTone.accent,
                          icon: Icons.check_rounded,
                          dense: true,
                        ),
                        const SizedBox(width: 6),
                      ],
                      NytoTag(members, tone: NytoTagTone.outline, dense: true),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: NytoColors.muted),
          ],
        ),
      ),
    );
  }
}
