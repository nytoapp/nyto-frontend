import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/clubs/data/clubs_models.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Search box at the top of Explore. Owns no state beyond the text field:
/// the parent holds the controller so "Show all plans" can clear it too.
class ExploreSearchField extends StatelessWidget {
  const ExploreSearchField({super.key, required this.controller, required this.onChanged, this.focusNode});

  final FocusNode? focusNode;

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onTapOutside: (_) => focusNode?.unfocus(),
          textInputAction: TextInputAction.search,
          onSubmitted: onChanged,
          maxLength: 120,
          style: DsText.label,
          cursorColor: DsColors.terracotta,
          decoration: InputDecoration(
            counterText: '',
            hintText: 'Search plans, places, clubs',
            hintStyle: DsText.callout,
            filled: true,
            fillColor: DsColors.card,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            prefixIcon: const Icon(LucideIcons.search, size: 18, color: DsColors.muted),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(LucideIcons.x, size: 18, color: DsColors.muted),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      controller.clear();
                      onChanged('');
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DsRadius.pill),
              borderSide: const BorderSide(color: DsColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DsRadius.pill),
              borderSide: const BorderSide(color: DsColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DsRadius.pill),
              borderSide: const BorderSide(color: DsColors.terracotta, width: 1.4),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal row of clubs and creators. Hidden entirely when there are none
/// or the request fails: discovery extras must never block the feed.
class ClubsStrip extends StatelessWidget {
  const ClubsStrip({super.key, required this.clubs, required this.onOpen, required this.onSeeAll});

  final List<ClubSummary> clubs;
  final ValueChanged<ClubSummary> onOpen;
  final VoidCallback onSeeAll;

  static const _avatar = 72.0;
  static const _tile = 92.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
        clipBehavior: Clip.none,
        itemCount: clubs.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          if (i == clubs.length) {
            return _Tile(
              label: 'See all',
              onTap: onSeeAll,
              child: const ColoredBox(
                color: DsColors.cream,
                child: Center(child: Icon(LucideIcons.arrowRight, size: 22, color: DsColors.ink2)),
              ),
            );
          }
          final club = clubs[i];
          final category = DsCategory.parse(club.category);
          return _Tile(
            label: club.name,
            verified: club.verified,
            onTap: () => onOpen(club),
            child: DsPhoto(club.coverImageUrl ?? category.fallbackPhoto, category: category),
          );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.onTap, required this.child, this.verified = false});

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: ClubsStrip._tile,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: ClubsStrip._avatar,
                    height: ClubsStrip._avatar,
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: DsGradients.brand),
                    child: ClipOval(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: DsColors.canvas, width: 2),
                          shape: BoxShape.circle,
                        ),
                        child: ClipOval(child: child),
                      ),
                    ),
                  ),
                  if (verified)
                    const Positioned(
                      right: 0,
                      bottom: 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: DsColors.canvas, shape: BoxShape.circle),
                        child: Padding(
                          padding: EdgeInsets.all(1.5),
                          child: Icon(LucideIcons.badgeCheck, size: 17, color: DsColors.cobalt),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: DsText.micro.copyWith(height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
