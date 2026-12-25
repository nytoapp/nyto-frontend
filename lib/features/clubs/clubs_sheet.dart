import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/clubs/club_screen.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/venues/venue_screen.dart';

/// Opens the Clubs & venues directory: one searchable page for the
/// communities and places that host plans on NYTO.
Future<void> showClubsSheet(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ClubsDirectoryScreen()));

enum _Filter { all, clubs, venues }

class ClubsDirectoryScreen extends StatefulWidget {
  const ClubsDirectoryScreen({super.key});

  @override
  State<ClubsDirectoryScreen> createState() => _ClubsDirectoryScreenState();
}

class _ClubsDirectoryScreenState extends State<ClubsDirectoryScreen> {
  final _search = TextEditingController();
  late Future<(List<ClubSummary>, List<VenueSummary>)> _data = _load();
  _Filter _filter = _Filter.all;
  String _query = '';

  Future<(List<ClubSummary>, List<VenueSummary>)> _load() async {
    final results = await Future.wait([
      clubsRepository.list().catchError((_) => const <ClubSummary>[]),
      clubsRepository.venues().catchError((_) => const <VenueSummary>[]),
    ]);
    final clubs = results[0] as List<ClubSummary>;
    final venues = results[1] as List<VenueSummary>;
    if (clubs.isEmpty && venues.isEmpty) {
      // Both empty may be an outage; let a real failure surface as an error.
      await clubsRepository.list();
    }
    return (clubs, venues);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Iterable<String?> fields) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return fields.any((f) => f != null && f.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DsColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: Icon(LucideIcons.arrowLeft, color: DsColors.ink),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: Text('Clubs & venues', style: DsText.title2)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
              child: Text('The communities and places that host plans on NYTO.', style: DsText.callout.c(DsColors.muted)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _SearchField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v.trim()),
                onClear: () {
                  _search.clear();
                  setState(() => _query = '');
                },
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (final f in _Filter.values) ...[
                    _FilterChip(
                      label: switch (f) {
                        _Filter.all => 'All',
                        _Filter.clubs => 'Clubs',
                        _Filter.venues => 'Venues',
                      },
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<(List<ClubSummary>, List<VenueSummary>)>(
                future: _data,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: List.generate(
                        5,
                        (_) => const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: DsSkeleton(height: 76, radius: DsRadius.md),
                        ),
                      ),
                    );
                  }
                  if (snap.hasError) {
                    return _Message(
                      icon: LucideIcons.wifiOff,
                      title: 'Couldn’t load the directory',
                      body: 'Check your connection and try again.',
                      action: DsButton(
                        'Try again',
                        style: DsButtonStyle.outline,
                        size: DsButtonSize.sm,
                        onTap: () => setState(() => _data = _load()),
                      ),
                    );
                  }
                  final (allClubs, allVenues) = snap.data!;
                  final clubs = _filter == _Filter.venues
                      ? const <ClubSummary>[]
                      : allClubs.where((c) => _matches([c.name, c.tagline, ...c.interests])).toList();
                  final venues = _filter == _Filter.clubs
                      ? const <VenueSummary>[]
                      : allVenues.where((v) => _matches([v.name, v.area, v.cuisine])).toList();
                  if (clubs.isEmpty && venues.isEmpty) {
                    return _Message(
                      icon: LucideIcons.searchX,
                      title: _query.isEmpty ? 'Nothing here yet' : 'No match for “$_query”',
                      body: _query.isEmpty
                          ? 'Clubs and venues in Hyderabad will show up here.'
                          : 'Try a name, an area like Madhapur, or a cuisine.',
                    );
                  }
                  return ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
                    children: [
                      if (clubs.isNotEmpty) ...[
                        if (_filter == _Filter.all) _Heading('Clubs', clubs.length),
                        for (final club in clubs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _ClubRow(
                              club: club,
                              onTap: () => ClubScreen.open(context, club.slug, preview: club),
                            ),
                          ),
                      ],
                      if (venues.isNotEmpty) ...[
                        if (_filter == _Filter.all) ...[
                          if (clubs.isNotEmpty) const SizedBox(height: 10),
                          _Heading('Venues', venues.length),
                        ],
                        for (final venue in venues)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _VenueRow(
                              venue: venue,
                              onTap: () => VenueScreen.open(
                                context,
                                PlanVenue(id: venue.id, name: venue.name, area: venue.area),
                                photo: venue.coverImageUrl,
                              ),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged, required this.onClear});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: DsColors.card,
        borderRadius: BorderRadius.circular(DsRadius.md),
        border: Border.all(color: DsColors.border),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(LucideIcons.search, size: 18, color: DsColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: DsText.body,
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search by name, area or cuisine',
                hintStyle: DsText.body.c(DsColors.faint),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, v, _) => v.text.isEmpty
                ? const SizedBox(width: 14)
                : IconButton(
                    tooltip: 'Clear',
                    icon: Icon(LucideIcons.x, size: 18, color: DsColors.muted),
                    onPressed: onClear,
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NytoPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? DsColors.ink : DsColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? DsColors.ink : DsColors.border),
        ),
        child: Text(label, style: DsText.label.c(selected ? DsColors.canvas : DsColors.ink)),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Row(
        children: [
          Text(title, style: DsText.headline),
          const SizedBox(width: 8),
          Text('$count', style: DsText.callout.c(DsColors.muted)),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, this.action});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
      child: Column(
        children: [
          Icon(icon, size: 32, color: DsColors.faint),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: DsText.headline),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: DsText.callout.c(DsColors.muted)),
          if (action case final a?) ...[const SizedBox(height: 16), a],
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.photo, required this.category});

  final String? photo;
  final DsCategory category;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(DsRadius.sm),
      child: SizedBox(width: 56, height: 56, child: DsPhoto(photo ?? category.fallbackPhoto, category: category)),
    );
  }
}

class _ClubRow extends StatelessWidget {
  const _ClubRow({required this.club, required this.onTap});

  final ClubSummary club;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = DsCategory.parse(club.category);
    return DsCard(
      radius: DsRadius.md,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        children: [
          _Thumb(photo: club.coverImageUrl, category: category),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(club.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                    ),
                    if (club.verified) ...[const SizedBox(width: 4), const Icon(LucideIcons.badgeCheck, size: 15, color: DsColors.cobalt)],
                  ],
                ),
                if (club.tagline case final t?) Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                const SizedBox(height: 2),
                Text(
                  club.following
                      ? 'Following'
                      : club.followers == 0
                      ? 'New on NYTO'
                      : '${club.followers} ${club.followers == 1 ? 'follower' : 'followers'}',
                  style: DsText.micro.c(club.following ? DsColors.emeraldDeep : DsColors.muted),
                ),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

class _VenueRow extends StatelessWidget {
  const _VenueRow({required this.venue, required this.onTap});

  final VenueSummary venue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = DsCategory.parse(venue.cuisine ?? 'dining');
    final place = [venue.cuisine, venue.area].whereType<String>().join(' · ');
    return DsCard(
      radius: DsRadius.md,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        children: [
          _Thumb(photo: venue.coverImageUrl, category: category),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(venue.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                if (place.isNotEmpty) Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                const SizedBox(height: 2),
                Text(
                  venue.upcoming == 0 ? 'No plans scheduled' : '${venue.upcoming} upcoming ${venue.upcoming == 1 ? 'plan' : 'plans'}',
                  style: DsText.micro.c(venue.upcoming == 0 ? DsColors.muted : DsColors.terracotta),
                ),
              ],
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}
