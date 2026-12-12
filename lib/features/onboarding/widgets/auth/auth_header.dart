import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Eyebrow → serif title → one line of subtext, with a soft entrance.
class AuthEditorialHeader extends StatelessWidget {
  const AuthEditorialHeader({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
  });

  final String? eyebrow;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow case final eyebrow?) ...[
          NytoReveal(
            child: Text(
              eyebrow.toUpperCase(),
              style: DsText.eyebrow.c(DsColors.terracotta),
            ),
          ),
          const SizedBox(height: NytoSpace.sm),
        ],
        NytoReveal(
          child: Semantics(
            header: true,
            child: Text(title, style: DsText.title1.c(DsColors.ink)),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: NytoSpace.sm),
          NytoReveal(
            index: 1,
            child: Text(subtitle!, style: DsText.body.c(DsColors.muted)),
          ),
        ],
      ],
    );
  }
}

/// Small text action ("Change number", "Use email instead").
class AuthBackLink extends StatelessWidget {
  const AuthBackLink({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: DsTextButton(label: label, icon: icon, onPressed: onTap),
    );
  }
}

class AppleLogoMark extends StatelessWidget {
  const AppleLogoMark({super.key, this.size = 22, this.color = Colors.black});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/brand/apple_logo.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
