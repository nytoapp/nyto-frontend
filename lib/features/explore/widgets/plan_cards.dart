import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/explore_format.dart';
import 'package:nyto_app/features/explore/widgets/plan_food.dart';

/// Hero tag shared by a card photo and the detail screen's header photo.
String planHeroTag(PlanCard p) => 'plan-photo-${p.source.name}-${p.id}';

/// The same plan can sit in several Explore rows at once, so every card gets
/// its own photo tag, and only the card that was tapped flies into the plan
/// page. Two heroes with one tag would break the transition.
abstract final class PlanHero {
  static String? _next;

  /// Called by a card as it opens its plan.
  static void launch(String tag) => _next = tag;

  /// The tag of the card that just opened a plan, once.
  static String? take() {
    final t = _next;
    _next = null;
    return t;
  }

  static String tagFor(PlanCard p, Object card) => '${planHeroTag(p)}#${identityHashCode(card)}';
}

/// "~19 min" travel pill when we know where you are, otherwise the area.
class PlanDistancePill extends StatelessWidget {
  const PlanDistancePill({super.key, required this.plan, required this.position});

  final PlanCard plan;
  final Position? position;

  @override
  Widget build(BuildContext context) {
    final km = UserPosition.kmTo(plan.location, position);
    if (km != null) {
      return DsGlassPill('~${TravelEstimate.cabMinutes(km)} min', icon: LucideIcons.navigation);
    }
    final area = plan.area;
    return area == null ? const SizedBox.shrink() : DsGlassPill(area, icon: LucideIcons.mapPin);
  }
}

/// Photo with the standard dark scrim.
class _PlanPhoto extends StatelessWidget {
  const _PlanPhoto({required this.plan, this.tag});

  final PlanCard plan;

  /// Hero tag; null for cards that don't open the plan page.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final photo = DsPhoto(plan.photo, category: plan.category);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (tag != null) Hero(tag: tag!, child: photo) else photo,
        const DecoratedBox(decoration: BoxDecoration(gradient: DsGradients.photo)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Compact card for the side-scrolling "Seats you can book right now" row.
class InstantPlanCard extends StatelessWidget {
  const InstantPlanCard({super.key, required this.plan, required this.position, required this.onOpen, required this.onBook});

  static const width = 284.0;

  final PlanCard plan;
  final Position? position;
  final VoidCallback onOpen;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final c = plan.category;
    return Semantics(
      button: true,
      label: '${plan.title}, ${ExploreFormat.when(plan.startsAt)}, ${ExploreFormat.spotsLeft(plan)}',
      child: DsCard(
        onTap: () {
          PlanHero.launch(PlanHero.tagFor(plan, this));
          onOpen();
        },
        padding: EdgeInsets.zero,
        clip: true,
        shadow: DsShadow.card,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 140,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _PlanPhoto(plan: plan, tag: PlanHero.tagFor(plan, this)),
                    Positioned(top: 12, left: 12, child: DsBadge(c.label, color: c.color)),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: PlanDistancePill(plan: plan, position: position),
                    ),
                    Positioned(
                      left: 14,
                      right: 12,
                      bottom: 10,
                      child: Row(
                        children: [
                          Expanded(child: Text(ExploreFormat.when(plan.startsAt), style: DsText.micro.c(DsColors.dateGold))),
                          DsGlassPill(ExploreFormat.spotsLeft(plan)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (plan.dietary case final d?) ...[DietaryMark(d, size: 13), const SizedBox(width: 6)],
                        Expanded(
                          child: Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.headline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(plan.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.caption),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: c.text, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(_vibe(plan), maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(c.text)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                decoration: BoxDecoration(
                  color: DsColors.canvas.withValues(alpha: 0.7),
                  border: Border(top: BorderSide(color: DsColors.border)),
                ),
                child: Row(
                  children: [
                    Expanded(child: _PriceText(plan: plan)),
                    // The host opens their own plan rather than booking it.
                    plan.hostedByMe
                        ? DsButton('Manage', size: DsButtonSize.sm, style: DsButtonStyle.soft, onTap: onOpen)
                        : DsButton(plan.isFree ? 'Join' : 'Book', size: DsButtonSize.sm, icon: LucideIcons.plus, onTap: onBook),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _vibe(PlanCard p) {
    if (p.taken == 0) return p.isFree ? 'Free · be the first to join' : 'Be the first to join';
    if (p.isFree) return '${p.taken} going · free to join';
    return p.crowdConfirmed ? 'Happening · ${p.taken} going' : '${p.taken} going so far';
  }
}

class _PriceText extends StatelessWidget {
  const _PriceText({required this.plan});

  final PlanCard plan;

  @override
  Widget build(BuildContext context) {
    if (plan.isFree) return Text('Free', style: DsText.price.c(DsColors.emerald));
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: ExploreFormat.price(plan), style: DsText.price),
          TextSpan(text: ' / ${ExploreFormat.unit(plan)}', style: DsText.caption),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Full-width editorial card for "Curated experiences taking bookings".
class EditorialPlanCard extends StatelessWidget {
  const EditorialPlanCard({super.key, required this.plan, required this.position, required this.onOpen, this.onOpenCommunity});

  final PlanCard plan;
  final Position? position;
  final VoidCallback onOpen;
  final VoidCallback? onOpenCommunity;

  @override
  Widget build(BuildContext context) {
    final c = plan.category;
    final badge = DsBadge(plan.badge, color: c.color, trailing: onOpenCommunity != null ? LucideIcons.chevronRight : null);
    return Semantics(
      button: true,
      label: '${plan.title}, ${ExploreFormat.when(plan.startsAt)}',
      child: DsCard(
        onTap: () {
          PlanHero.launch(PlanHero.tagFor(plan, this));
          onOpen();
        },
        padding: EdgeInsets.zero,
        clip: true,
        shadow: DsShadow.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 196,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _PlanPhoto(plan: plan, tag: PlanHero.tagFor(plan, this)),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: [
                        Flexible(
                          child: onOpenCommunity == null ? badge : NytoPressable(onTap: onOpenCommunity, scale: 0.95, child: badge),
                        ),
                        // Three pills don't fit; the area is on the line under the title anyway.
                        if (plan.findCompany) ...[
                          const SizedBox(width: 8),
                          const DsGlassPill('Find company'),
                        ] else ...[
                          const SizedBox(width: 8),
                          PlanDistancePill(plan: plan, position: position),
                        ],
                      ],
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(ExploreFormat.when(plan.startsAt), style: DsText.micro.c(DsColors.dateGold)),
                            if (plan.dietary case final d?) ...[const SizedBox(width: 8), DietaryMark(d, size: 13, onDark: true)],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(plan.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.title2.c(Colors.white)),
                        const SizedBox(height: 4),
                        Text(
                          plan.venueName.trim().isNotEmpty ? plan.venueName : plan.place,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.caption.c(Colors.white.withValues(alpha: 0.85)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (plan.subtitle case final s?) ...[
                    Text(s, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.body),
                    const SizedBox(height: 12),
                  ],
                  DsInfoStrip(category: c, left: ExploreFormat.crowd(plan), right: plan.paymentNote),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (plan.guestInitials.isNotEmpty) ...[
                        DsAvatarStack(initials: plan.guestInitials.take(2).toList(), extra: (plan.taken - 2).clamp(0, 99)),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          plan.guestInitials.isEmpty ? ExploreFormat.spotsLeft(plan) : ExploreFormat.leftShort(plan),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.labelSm,
                        ),
                      ),
                      IgnorePointer(
                        child: plan.hostedByMe
                            ? DsButton(
                                'You’re hosting',
                                size: DsButtonSize.md,
                                style: DsButtonStyle.soft,
                                trailingIcon: LucideIcons.arrowRight,
                                onTap: () {},
                              )
                            : DsButton(
                                plan.isFree ? 'Free to join' : '${ExploreFormat.price(plan)} / ${ExploreFormat.unit(plan)}',
                                size: DsButtonSize.md,
                                trailingIcon: LucideIcons.arrowRight,
                                onTap: () {},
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

// ─────────────────────────────────────────────────────────────────────────────

/// Small photo tile for "Coming up soon".
class ComingSoonTile extends StatelessWidget {
  const ComingSoonTile({super.key, required this.plan, required this.now, required this.onTap});

  final PlanCard plan;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final opens = plan.bookingOpensAt;
    return Semantics(
      button: true,
      label: '${plan.title}. ${opens == null ? '' : ExploreFormat.opensIn(opens, now)}. Tap to get notified.',
      child: NytoPressable(
        onTap: onTap,
        scale: 0.96,
        child: Container(
          width: 172,
          height: 156,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(DsRadius.md), boxShadow: DsShadow.card),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _PlanPhoto(plan: plan),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (opens != null) DsGlassPill(ExploreFormat.opensIn(opens, now), icon: LucideIcons.bellRing),
                    const Spacer(),
                    Text(
                      ExploreFormat.when(plan.startsAt).split(' · ').first.toUpperCase(),
                      style: DsText.micro.copyWith(letterSpacing: 0.6).c(DsColors.dateGold),
                    ),
                    const SizedBox(height: 3),
                    Text(plan.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.label.c(Colors.white)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
