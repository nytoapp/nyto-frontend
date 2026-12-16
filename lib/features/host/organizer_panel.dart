import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/clubs/club_screen.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/host/data/host_models.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/host/hosted_plan_screen.dart';

/// The Organizer side of Profile: your host tier or club, posting a plan,
/// door check-in for today, and how each plan is selling.
class OrganizerPanel extends StatefulWidget {
  const OrganizerPanel({super.key, this.repository});

  final HostRepository? repository;

  @override
  State<OrganizerPanel> createState() => _OrganizerPanelState();
}

class _OrganizerPanelState extends State<OrganizerPanel> {
  late final HostRepository _repo = widget.repository ?? hostRepository;
  late Future<HostOverview> _overview = _repo.overview();

  void _reload() => setState(() {
    _overview = _repo.overview();
  });

  Future<void> _post() async {
    if (await HostPlanScreen.open(context) == true) _reload();
  }

  Future<void> _manage(HostedPlanRow row) async {
    await HostedPlanScreen.open(context, row.id);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HostOverview>(
      future: _overview,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Column(
            children: [
              DsSkeleton(height: 120, radius: DsRadius.lg),
              SizedBox(height: 12),
              DsSkeleton(height: 80, radius: DsRadius.lg),
            ],
          );
        }
        final o = snap.data;
        if (o == null) {
          final e = snap.error;
          return DsCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(e is ApiException ? e.message : 'Couldn’t load your hosting.', style: DsText.callout),
                const SizedBox(height: 12),
                DsButton('Try again', style: DsButtonStyle.outline, size: DsButtonSize.sm, onTap: _reload),
              ],
            ),
          );
        }
        final doorOpen = o.upcoming.where((r) => r.door == DoorState.open).toList();
        final later = o.upcoming.where((r) => r.door != DoorState.open).toList();
        final showList = o.isEmpty || later.isNotEmpty || o.recent.isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TierCard(overview: o),
            const SizedBox(height: 12),
            DsButton(
              o.tier == HostTier.organizer ? 'Post event + poster' : 'Host a plan',
              icon: LucideIcons.plus,
              style: DsButtonStyle.brand,
              expand: true,
              onTap: _post,
            ),
            if (doorOpen.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text('DOOR CHECK-IN OPEN', style: DsText.eyebrow.c(DsColors.emeraldDeep)),
              const SizedBox(height: 10),
              for (final r in doorOpen)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PlanRow(row: r, onTap: () => _manage(r), door: true),
                ),
            ],
            if (showList) ...[
              const SizedBox(height: 18),
              Text('YOUR PLANS', style: DsText.eyebrow.c(DsColors.muted)),
              const SizedBox(height: 10),
            ],
            if (o.isEmpty)
              DsCard(
                padding: const EdgeInsets.all(18),
                child: Text('Nothing hosted yet. Post a plan and it shows up here with spots sold and check-ins.', style: DsText.callout),
              )
            else ...[
              for (final r in later)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PlanRow(row: r, onTap: () => _manage(r)),
                ),
              for (final r in o.recent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PlanRow(row: r, onTap: () => _manage(r), past: true),
                ),
            ],
            const SizedBox(height: 18),
            const _PayoutsNote(),
          ],
        );
      },
    );
  }
}

class _TierCard extends StatelessWidget {
  const _TierCard({required this.overview});

  final HostOverview overview;

  @override
  Widget build(BuildContext context) {
    final club = overview.club;
    final organizer = overview.tier == HostTier.organizer;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: DsGradients.club, borderRadius: BorderRadius.circular(DsRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(organizer ? LucideIcons.badgeCheck : LucideIcons.user, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(organizer ? 'VERIFIED ORGANIZER' : 'MEMBER HOST', style: DsText.eyebrow.c(Colors.white)),
              const Spacer(),
              if (club != null)
                GestureDetector(
                  onTap: () => ClubScreen.open(context, club.slug),
                  child: Text('View public page ›', style: DsText.labelSm.c(Colors.white)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(club?.name ?? 'Plans for up to 8 people', style: DsText.title3.c(Colors.white)),
          const SizedBox(height: 4),
          Text(
            club != null
                ? '${club.followers} ${club.followers == 1 ? 'follower' : 'followers'} · up to 150 spots · posters'
                : 'Dinners, movies, games and more. Clubs and venues approved by NYTO can host up to 150.',
            style: DsText.caption.c(Colors.white.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.row, required this.onTap, this.door = false, this.past = false});

  final HostedPlanRow row;
  final VoidCallback onTap;
  final bool door;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final category = DsCategory.parse(row.category);
    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(DsRadius.sm),
            child: SizedBox(width: 54, height: 54, child: DsPhoto(row.coverImageUrl ?? category.fallbackPhoto, category: category)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                Text(ExploreFormat.when(row.startsAt), style: DsText.micro.c(DsColors.muted)),
                const SizedBox(height: 2),
                Text(
                  past
                      ? (row.sold == 0 ? 'No one booked' : '${row.checkedIn} of ${row.sold} showed up')
                      : '${row.sold} of ${row.capacity} spots taken',
                  style: DsText.micro.c(past ? DsColors.muted : DsColors.violet),
                ),
              ],
            ),
          ),
          if (door)
            const DsBadge.soft('Check in', color: DsColors.emeraldSoft, fg: DsColors.emeraldDeep, icon: LucideIcons.scanLine)
          else
            const Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
        ],
      ),
    );
  }
}

class _PayoutsNote extends StatelessWidget {
  const _PayoutsNote();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: DsColors.cream, borderRadius: BorderRadius.circular(DsRadius.md)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(LucideIcons.wallet, size: 18, color: DsColors.ink2),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Earnings and payouts for paid plans are coming soon. Until then, NYTO settles them with you directly.',
            style: DsText.caption.c(DsColors.ink2),
          ),
        ),
      ],
    ),
  );
}
