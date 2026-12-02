import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/meetups/meetup_detail_screen.dart';
import 'package:nyto_app/features/meetups/meetup_group_screen.dart';

enum MeetupsFilter { all, groups, free, paid }

class MeetupsLaneTab extends StatefulWidget {
  const MeetupsLaneTab({
    super.key,
    required this.locationLabel,
    required this.onBell,
    required this.onChangeLocation,
    required this.productSwitch,
  });

  final String locationLabel;
  final VoidCallback onBell;
  final VoidCallback onChangeLocation;
  final Widget productSwitch;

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
        _meetups = meetupRows.map(Meetup.fromJson).toList();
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
        _error = 'Could not load meetups.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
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
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.locationLabel,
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
            'What’s happening today',
            style: GoogleFonts.dmSerifDisplay(
              fontSize: 30,
              height: 1.1,
              color: NytoColors.cream,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: widget.productSwitch,
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            children: [
              for (final f in MeetupsFilter.values) ...[
                _Chip(
                  label: switch (f) {
                    MeetupsFilter.all => 'All',
                    MeetupsFilter.groups => 'Groups',
                    MeetupsFilter.free => 'No ticket',
                    MeetupsFilter.paid => 'Hosted ticket',
                  },
                  selected: _filter == f,
                  onTap: () {
                    setState(() => _filter = f);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: RefreshIndicator(
            color: NytoColors.cta,
            backgroundColor: NytoColors.surface,
            onRefresh: _load,
            child: _loading
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      Center(
                        child: CircularProgressIndicator(color: NytoColors.cta),
                      ),
                    ],
                  )
                : _error != null
                    ? ListView(
                        children: [
                          const SizedBox(height: 60),
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.dmSans(
                                color: NytoColors.cream.withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                        ],
                      )
                    : _filter == MeetupsFilter.groups
                        ? _GroupsList(groups: _groups)
                        : _MeetupsList(meetups: _meetups),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected
              ? NytoColors.cta.withValues(alpha: 0.18)
              : NytoColors.surfaceElevated,
          border: Border.all(
            color: selected ? NytoColors.cta : NytoColors.border,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? NytoColors.headline : NytoColors.subtext,
          ),
        ),
      ),
    );
  }
}

class _GroupsList extends StatelessWidget {
  const _GroupsList({required this.groups});

  final List<MeetupGroupSummary> groups;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          Text(
            'No groups yet.',
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(color: NytoColors.subtext),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
      itemCount: groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final g = groups[i];
        final initial = g.name.isNotEmpty ? g.name[0].toUpperCase() : 'G';
        return InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MeetupGroupScreen(groupId: g.id),
              ),
            );
          },
          borderRadius: BorderRadius.circular(20),
          child: NytoGlass.panel(
            borderRadius: 20,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: NytoColors.goldSoft,
                    border: Border.all(
                      color: NytoColors.gold.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    initial,
                    style: GoogleFonts.dmSerifDisplay(
                      fontSize: 20,
                      color: NytoColors.gold,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.name,
                        style: GoogleFonts.dmSerifDisplay(
                          fontSize: 19,
                          color: NytoColors.headline,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${g.memberCount} members · ${g.joined ? 'Joined' : 'Explore community'}',
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          color: g.joined
                              ? NytoColors.moss
                              : NytoColors.subtext,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: NytoColors.muted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MeetupsList extends StatelessWidget {
  const _MeetupsList({required this.meetups});

  final List<Meetup> meetups;

  @override
  Widget build(BuildContext context) {
    if (meetups.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          Text(
            'No published meetups right now.',
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(color: NytoColors.subtext),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
      itemCount: meetups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        final m = meetups[i];
        final badgeBg = m.isFree ? NytoColors.mossSoft : NytoColors.goldSoft;
        final badgeInk = m.isFree ? NytoColors.moss : NytoColors.gold;
        return InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MeetupDetailScreen(meetupId: m.id),
              ),
            );
          },
          borderRadius: BorderRadius.circular(20),
          child: NytoGlass.panel(
            borderRadius: 20,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: badgeBg,
                      ),
                      child: Text(
                        m.isFree ? 'NO TICKET' : 'HOSTED TICKET',
                        style: GoogleFonts.dmSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: badgeInk,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      m.isFree ? 'Free' : '₹${m.pricing.total}',
                      style: GoogleFonts.dmSerifDisplay(
                        fontSize: 18,
                        color: NytoColors.champagne,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  m.title,
                  style: GoogleFonts.dmSerifDisplay(
                    fontSize: 22,
                    height: 1.18,
                    color: NytoColors.headline,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 14,
                      color: NytoColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        m.publicLocation,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(
                          fontSize: 12.5,
                          color: NytoColors.subtext,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: NytoColors.cta.withValues(alpha: 0.14),
                      ),
                      child: Text(
                        '${m.seatsLeft} left',
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: NytoColors.ctaSoft,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
