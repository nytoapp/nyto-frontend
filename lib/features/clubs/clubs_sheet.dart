import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/clubs/club_screen.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Directory of clubs and venues in the city. Verified clubs come first.
Future<void> showClubsSheet(BuildContext context) {
  return showDsSheet<void>(
    context,
    title: 'Clubs & venues',
    subtitle: 'Communities that host plans on NYTO. Follow one to hear first when they post.',
    builder: (ctx) => _ClubsList(
      onOpen: (club) {
        Navigator.pop(ctx);
        ClubScreen.open(context, club.slug, preview: club);
      },
    ),
  );
}

class _ClubsList extends StatefulWidget {
  const _ClubsList({required this.onOpen});

  final ValueChanged<ClubSummary> onOpen;

  @override
  State<_ClubsList> createState() => _ClubsListState();
}

class _ClubsListState extends State<_ClubsList> {
  late Future<List<ClubSummary>> _clubs = clubsRepository.list();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ClubSummary>>(
      future: _clubs,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            children: List.generate(
              4,
              (_) => const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: DsSkeleton(height: 76, radius: DsRadius.md),
              ),
            ),
          );
        }
        if (snap.hasError) {
          return Column(
            children: [
              Text('Couldn’t load clubs.', style: DsText.callout),
              const SizedBox(height: 12),
              DsButton(
                'Try again',
                style: DsButtonStyle.outline,
                size: DsButtonSize.sm,
                onTap: () {
                  setState(() {
                    _clubs = clubsRepository.list();
                  });
                },
              ),
            ],
          );
        }
        final clubs = snap.data ?? const <ClubSummary>[];
        if (clubs.isEmpty) return Text('No clubs in your city yet.', style: DsText.callout);
        return Column(
          children: [
            for (final club in clubs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ClubRow(club: club, onTap: () => widget.onOpen(club)),
              ),
          ],
        );
      },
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
          ClipRRect(
            borderRadius: BorderRadius.circular(DsRadius.sm),
            child: SizedBox(width: 52, height: 52, child: DsPhoto(club.coverImageUrl ?? category.fallbackPhoto, category: category)),
          ),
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
                  club.followers == 0
                      ? 'New on NYTO'
                      : '${club.followers} ${club.followers == 1 ? 'follower' : 'followers'}${club.following ? ' · Following' : ''}',
                  style: DsText.micro.c(club.following ? DsColors.emeraldDeep : DsColors.muted),
                ),
              ],
            ),
          ),
          const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}
