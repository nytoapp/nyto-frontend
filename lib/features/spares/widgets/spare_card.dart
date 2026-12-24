import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the phone's maps app with a route to the spare. Free: it only hands
/// a link to Google Maps; no paid maps API is involved.
Future<bool> openDirections(Spare s) {
  final uri = s.hasPoint
      ? Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${s.lat},${s.lng}'})
      : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${s.place}, Hyderabad'});
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// A spare on the Explore rail: what it is, how far, when, and what it costs.
class SpareCard extends StatelessWidget {
  const SpareCard({super.key, required this.spare, required this.onOpen});

  static const double width = 236;
  static const double height = 240;

  final Spare spare;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final c = s.kind.category;
    final distance = s.distanceLabel;
    return Semantics(
      button: true,
      label: '${s.kind.unit}: ${s.title}, ${s.place}${distance == null ? '' : ', $distance away'}',
      child: NytoPressable(
        onTap: onOpen,
        child: Container(
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.lg),
            border: Border.all(color: DsColors.border),
            boxShadow: DsShadow.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 128,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DsPhoto(s.kind.photo, category: c),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x33000000), Color(0x00000000), Color(0x8C000000)],
                          stops: [0, 0.45, 1],
                        ),
                      ),
                    ),
                    Positioned(left: 12, top: 12, child: DsGlassPill(s.kind.unit, icon: s.kind.icon)),
                    if (distance != null) Positioned(right: 12, top: 12, child: DsGlassPill(distance, icon: LucideIcons.navigation)),
                    Positioned(
                      left: 14,
                      bottom: 12,
                      right: 14,
                      child: Text(
                        ExploreFormat.when(s.startsAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.labelSm.c(Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.headline),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(LucideIcons.mapPin, size: 13, color: DsColors.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(s.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Text(s.priceLabel, style: DsText.label.c(s.pricePerSpot == 0 ? DsColors.emeraldDeep : DsColors.ink)),
                          const Spacer(),
                          _Status(spare: s),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.spare});

  final Spare spare;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final (String text, Color fg, Color bg) = s.isPoster
        ? ('Yours', DsColors.violet, DsColors.violetSoft)
        : s.claimed
        ? ('Claimed', DsColors.emeraldDeep, DsColors.emeraldSoft)
        : ('${s.kind.units(s.spotsLeft)} left', s.kind.category.text, s.kind.category.soft);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(DsRadius.pill)),
      child: Text(text, style: DsText.micro.c(fg)),
    );
  }
}

/// A spare in Passes: what, when, and where the ticket stands.
class SparePassRow extends StatelessWidget {
  const SparePassRow({super.key, required this.spare, required this.onOpen});

  final Spare spare;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = spare;
    final c = s.kind.category;
    final unlocks = s.ticketUnlocksAt;
    final (String status, Color tone) = switch (s) {
      Spare(state: SpareState.cancelled) => ('Taken down', DsColors.danger),
      Spare(isPoster: true) when s.claimers.isNotEmpty => ('${s.claimers.length} claimed', DsColors.emeraldDeep),
      Spare(isPoster: true) => ('Waiting for someone', DsColors.muted),
      Spare(hasTicket: true) when unlocks != null && !DateTime.now().isBefore(unlocks) => ('Ticket ready', DsColors.violet),
      Spare(hasTicket: true) when unlocks != null => ('Ticket at ${ExploreFormat.time(unlocks)}', DsColors.violet),
      _ => (
        switch (s.pricePerSpot) {
          0 => 'You’re in · free',
          null => 'You’re in · split the bill',
          _ => 'You’re in · pay ${s.posterName}',
        },
        DsColors.emeraldDeep,
      ),
    };
    return NytoPressable(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.lg),
          border: Border.all(color: DsColors.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(DsRadius.md),
              child: SizedBox(
                width: 72,
                height: 72,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DsPhoto(s.kind.photo, category: c),
                    ColoredBox(color: Colors.black.withValues(alpha: 0.25)),
                    Center(child: Icon(s.kind.icon, color: Colors.white, size: 22)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.kind.unit.toUpperCase(), style: DsText.micro.c(c.text)),
                  const SizedBox(height: 3),
                  Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.headline),
                  const SizedBox(height: 2),
                  Text(
                    '${ExploreFormat.when(s.startsAt)} · ${s.venueName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.caption,
                  ),
                  const SizedBox(height: 6),
                  Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.labelSm.c(tone)),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
          ],
        ),
      ),
    );
  }
}
