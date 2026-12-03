import 'package:flutter/material.dart';

import 'package:nyto_app/core/theme/app_theme.dart';

/// One option in the spatial bubble carousel (reusable across onboarding).
class BubbleCarouselItem {
  const BubbleCarouselItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
}

/// Two bubble fill states — focused forest orb vs quiet linen side bubbles.
abstract final class BubbleCarouselTokens {
  static const focusedGradient = [
    NytoColors.ctaSoft,
    NytoColors.ctaDeep,
  ];

  static const unfocusedGradient = [
    NytoColors.surfaceElevated,
    NytoColors.surfaceSoft,
  ];

  /// Off-centre bubbles that are already picked.
  static const selectedGradient = [
    NytoColors.ctaTint,
    NytoColors.ctaTint,
  ];
}
