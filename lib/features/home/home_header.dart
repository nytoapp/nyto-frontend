import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Top of the Home tab — shared by the Tables and Meetups lanes so switching
/// between them never moves the header.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.locationLabel,
    required this.onChangeLocation,
    required this.productSwitch,
  });

  final String locationLabel;
  final VoidCallback onChangeLocation;
  final Widget productSwitch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.xs,
        NytoSpace.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LocationButton(label: locationLabel, onTap: onChangeLocation),
          const SizedBox(height: NytoSpace.md),
          Text('What’s alive\nnear you', style: NytoText.display),
          const SizedBox(height: NytoSpace.lg),
          productSwitch,
        ],
      ),
    );
  }
}

class _LocationButton extends StatelessWidget {
  const _LocationButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Change area. Current: $label',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
          decoration: BoxDecoration(
            color: NytoColors.surfaceElevated,
            borderRadius: BorderRadius.circular(NytoRadius.pill),
            border: Border.all(color: NytoColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.near_me_rounded,
                size: 16,
                color: NytoColors.cta,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NytoText.label.copyWith(fontSize: 14),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.expand_more_rounded,
                size: 18,
                color: NytoColors.subtext,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
