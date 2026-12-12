import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';

/// One option in the spatial bubble carousel.
///
/// Each bubble carries its own colours so a carousel of categories reads like
/// the rest of the app (Dining coral, Sports green, Movies violet, …).
@immutable
class BubbleCarouselItem {
  const BubbleCarouselItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    this.gradient = const [DsColors.terracotta, DsColors.magenta],
    this.soft = DsColors.terracottaSoft,
    this.accent = DsColors.terracotta,
  });

  /// Builds a bubble from an app category so colours and icons always match
  /// Explore.
  BubbleCarouselItem.category(DsCategory category, {required this.id, required this.title, required this.description})
    : icon = category.icon,
      gradient = category.gradientColors,
      soft = category.soft,
      accent = category.color;

  final String id;
  final String title;
  final String description;
  final IconData icon;

  /// Fill of the focused orb, top-left → bottom-right.
  final List<Color> gradient;

  /// Rest fill of an off-centre bubble that's already picked.
  final Color soft;

  /// Check badge + picked-border colour.
  final Color accent;
}
