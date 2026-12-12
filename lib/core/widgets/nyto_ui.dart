import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/theme/app_theme.dart';
import 'package:nyto_app/core/theme/nyto_tokens.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';

/// NYTO component kit. Every screen builds from these so the app reads as
/// one product: ink buttons, one green accent, hairline cards, serif titles.
///
/// Import with `package:nyto_app/core/widgets/nyto_ui.dart`; it re-exports
/// the colour and type tokens.
export 'package:nyto_app/core/theme/app_theme.dart' show NytoColors;
export 'package:nyto_app/core/theme/nyto_tokens.dart';
export 'package:nyto_app/core/widgets/nyto_motion.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Buttons
// ═══════════════════════════════════════════════════════════════════════════

enum NytoButtonVariant {
  /// Ink pill, white label. One per screen.
  primary,

  /// White pill with hairline border.
  secondary,

  /// White pill, danger border + label.
  destructive,

  /// Green label, no fill.
  text,

  /// White pill for dark surfaces (cinematic hero, ticket).
  onDark,
}

enum NytoButtonSize { large, medium, small }

class NytoButton extends StatelessWidget {
  const NytoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = NytoButtonVariant.primary,
    this.size = NytoButtonSize.large,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = true,
  });

  const NytoButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = NytoButtonSize.large,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = true,
  }) : variant = NytoButtonVariant.secondary;

  const NytoButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = NytoButtonSize.large,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = true,
  }) : variant = NytoButtonVariant.destructive;

  const NytoButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = NytoButtonSize.medium,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = false,
  }) : variant = NytoButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final NytoButtonVariant variant;
  final NytoButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;

  /// Shows a spinner and blocks taps; label stays for layout stability.
  final bool loading;

  /// Fill the available width (default for large buttons).
  final bool expand;

  double get _height => switch (size) {
        NytoButtonSize.large => 56,
        NytoButtonSize.medium => 46,
        NytoButtonSize.small => 36,
      };

  double get _fontSize => switch (size) {
        NytoButtonSize.large => 16,
        NytoButtonSize.medium => 15,
        NytoButtonSize.small => 13.5,
      };

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;

    final (Color fill, Color fg, Color? stroke) = switch (variant) {
      NytoButtonVariant.primary => enabled || loading
          ? (NytoColors.primaryCta, NytoColors.onPrimaryCta, null)
          : (NytoColors.surfaceHighlight, NytoColors.muted, null),
      NytoButtonVariant.secondary => (
          NytoColors.surfaceElevated,
          enabled ? NytoColors.headline : NytoColors.muted,
          NytoColors.borderStrong,
        ),
      NytoButtonVariant.destructive => (
          NytoColors.surfaceElevated,
          enabled ? NytoColors.danger : NytoColors.muted,
          enabled
              ? NytoColors.danger.withValues(alpha: 0.4)
              : NytoColors.border,
        ),
      NytoButtonVariant.text => (
          Colors.transparent,
          enabled ? NytoColors.cta : NytoColors.muted,
          null,
        ),
      NytoButtonVariant.onDark => (
          Colors.white,
          NytoColors.headline,
          null,
        ),
    };

    final hPad = switch (size) {
      NytoButtonSize.large => 24.0,
      NytoButtonSize.medium => 20.0,
      NytoButtonSize.small => 14.0,
    };
    final iconSize = size == NytoButtonSize.small ? 16.0 : 19.0;

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else ...[
          if (icon != null) ...[
            Icon(icon, size: iconSize, color: fg),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NytoText.button.copyWith(fontSize: _fontSize, color: fg),
            ),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: 8),
            Icon(trailingIcon, size: iconSize, color: fg),
          ],
        ],
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onPressed!();
              }
            : null,
        haptic: false,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: _height,
          padding: EdgeInsets.symmetric(
            horizontal: variant == NytoButtonVariant.text ? 4 : hPad,
          ),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(NytoRadius.pill),
            border: stroke == null ? null : Border.all(color: stroke),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Circular icon button — back, close, share, more.
class NytoIconButton extends StatelessWidget {
  const NytoIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.onDark = false,
    this.size = 42,
    this.tooltip,
    this.badge = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  /// Translucent white chip for use on photos and dark hero cards.
  final bool onDark;
  final double size;
  final String? tooltip;

  /// Small green dot in the corner (unread, new).
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final button = NytoPressable(
      onTap: onPressed,
      child: SizedBox(
        width: size < 44 ? 44 : size,
        height: size < 44 ? 44 : size,
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: onDark
                      ? Colors.black.withValues(alpha: 0.28)
                      : NytoColors.surfaceElevated,
                  border: Border.all(
                    color: onDark
                        ? Colors.white.withValues(alpha: 0.22)
                        : NytoColors.border,
                  ),
                ),
                child: Icon(
                  icon,
                  size: size * 0.43,
                  color: onDark ? Colors.white : NytoColors.headline,
                ),
              ),
              if (badge)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: NytoColors.cta,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: NytoColors.surfaceElevated,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: tooltip,
      child: tooltip == null ? button : Tooltip(message: tooltip!, child: button),
    );
  }
}

class NytoBackButton extends StatelessWidget {
  const NytoBackButton({super.key, this.onDark = false, this.onPressed});

  final bool onDark;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return NytoIconButton(
      icon: Icons.arrow_back_rounded,
      tooltip: 'Back',
      onDark: onDark,
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Tags & chips
// ═══════════════════════════════════════════════════════════════════════════

enum NytoTagTone {
  /// Soft grey fill, ink label.
  neutral,

  /// Coral tint fill, deep-coral label.
  accent,

  /// Green tint fill, green label: verified, done, approved.
  success,

  /// Ink fill, white label.
  ink,

  /// Translucent white on dark surfaces.
  onDark,

  /// Danger tint.
  danger,

  /// Hairline outline only.
  outline,
}

/// Small status / category pill. Pair colour with an icon or label — never
/// rely on colour alone.
class NytoTag extends StatelessWidget {
  const NytoTag(
    this.label, {
    super.key,
    this.tone = NytoTagTone.neutral,
    this.icon,
    this.dense = false,
  });

  final String label;
  final NytoTagTone tone;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color? stroke) = switch (tone) {
      NytoTagTone.neutral => (NytoColors.surfaceSoft, NytoColors.headline, null),
      NytoTagTone.accent => (NytoColors.ctaTint, NytoColors.ctaDeep, null),
      NytoTagTone.success => (NytoColors.mossSoft, NytoColors.moss, null),
      NytoTagTone.ink => (NytoColors.primaryCta, Colors.white, null),
      NytoTagTone.onDark => (
          Colors.white.withValues(alpha: 0.14),
          Colors.white,
          Colors.white.withValues(alpha: 0.18),
        ),
      NytoTagTone.danger => (
          NytoColors.danger.withValues(alpha: 0.08),
          NytoColors.danger,
          null,
        ),
      NytoTagTone.outline => (
          Colors.transparent,
          NytoColors.subtext,
          NytoColors.borderStrong,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(NytoRadius.pill),
        border: stroke == null ? null : Border.all(color: stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NytoText.label.copyWith(
                fontSize: dense ? 11.5 : 12.5,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Selectable filter / interest chip. Selected = green tint + green border.
class NytoChip extends StatelessWidget {
  const NytoChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.trailingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? NytoColors.ctaDeep : NytoColors.headline;
    return Semantics(
      button: true,
      selected: selected,
      child: NytoPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? NytoColors.ctaTint : NytoColors.surfaceElevated,
            borderRadius: BorderRadius.circular(NytoRadius.pill),
            border: Border.all(
              color: selected ? NytoColors.cta : NytoColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: selected ? NytoColors.cta : NytoColors.subtext),
                const SizedBox(width: 6),
              ],
              Text(label, style: NytoText.label.copyWith(fontSize: 13.5, color: fg)),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(trailingIcon, size: 16, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Surfaces
// ═══════════════════════════════════════════════════════════════════════════

/// White card: hairline border + one soft shadow. Optional tap + selected.
class NytoCard extends StatelessWidget {
  const NytoCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(NytoSpace.md),
    this.radius = NytoRadius.card,
    this.selected = false,
    this.flat = false,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool selected;

  /// No shadow — for cards nested in other surfaces or dense lists.
  final bool flat;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: padding,
      decoration: BoxDecoration(
        color: selected ? NytoColors.ctaTint : (color ?? NytoColors.surfaceElevated),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? NytoColors.cta : NytoColors.border,
          width: selected ? 1.5 : 1,
        ),
        boxShadow: flat || selected ? null : NytoShadow.card,
      ),
      child: child,
    );
    if (onTap == null) return card;
    return NytoPressable(onTap: onTap, child: card);
  }
}

/// Hairline divider used inside cards and lists.
class NytoDivider extends StatelessWidget {
  const NytoDivider({super.key, this.indent = 0, this.onDark = false});

  final double indent;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(
        height: 1,
        color: onDark ? Colors.white.withValues(alpha: 0.12) : NytoColors.border,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Headings
// ═══════════════════════════════════════════════════════════════════════════

/// Big screen title: optional eyebrow → serif title → one-line subtext.
class NytoScreenTitle extends StatelessWidget {
  const NytoScreenTitle({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
    this.large = true,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(eyebrow!.toUpperCase(), style: NytoText.eyebrow),
                const SizedBox(height: 8),
              ],
              Text(title, style: large ? NytoText.title1 : NytoText.title2),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: NytoText.callout),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: NytoSpace.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// Section header inside a screen: serif title, optional line, optional link.
class NytoSectionHeader extends StatelessWidget {
  const NytoSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Small icon before the title (e.g. bolt for Instant).
  final IconData? leading;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (leading != null) ...[
                    Icon(leading, size: 20, color: NytoColors.cta),
                    const SizedBox(width: 6),
                  ],
                  Flexible(child: Text(title, style: NytoText.title3)),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(subtitle!, style: NytoText.footnote),
              ],
            ],
          ),
        ),
        if (actionLabel != null)
          NytoPressable(
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 0, 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: NytoText.label.copyWith(color: NytoColors.cta),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: NytoColors.cta,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Segmented control (sliding ink pill)
// ═══════════════════════════════════════════════════════════════════════════

class NytoSegment {
  const NytoSegment(this.label, {this.icon, this.count = 0});

  final String label;
  final IconData? icon;

  /// Shows a green count badge when > 0 (e.g. Requests).
  final int count;
}

class NytoSegmented extends StatelessWidget {
  const NytoSegmented({
    super.key,
    required this.segments,
    required this.index,
    required this.onChanged,
  });

  final List<NytoSegment> segments;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: NytoColors.surfaceSoft,
        borderRadius: BorderRadius.circular(NytoRadius.pill),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / segments.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: w * index,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    color: NytoColors.primaryCta,
                    borderRadius: BorderRadius.circular(NytoRadius.pill),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < segments.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (i == index) return;
                            HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                          child: _SegmentLabel(
                            segment: segments[i],
                            selected: i == index,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel({required this.segment, required this.selected});

  final NytoSegment segment;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : NytoColors.subtext;
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (segment.icon != null) ...[
            Icon(segment.icon, size: 16, color: fg),
            const SizedBox(width: 6),
          ],
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: NytoText.label.copyWith(fontSize: 14, color: fg),
            child: Text(segment.label),
          ),
          if (segment.count > 0) ...[
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: NytoColors.cta,
                borderRadius: BorderRadius.circular(NytoRadius.pill),
              ),
              child: Text(
                segment.count > 99 ? '99+' : '${segment.count}',
                style: NytoText.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// States: empty, error, loading
// ═══════════════════════════════════════════════════════════════════════════

/// Honest empty state: what is missing and what to do.
class NytoEmptyState extends StatelessWidget {
  const NytoEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: NytoSpace.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: NytoColors.ctaTint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: NytoColors.cta),
          ),
          const SizedBox(height: NytoSpace.lg),
          Text(title, textAlign: TextAlign.center, style: NytoText.title3),
          const SizedBox(height: NytoSpace.xs),
          Text(message, textAlign: TextAlign.center, style: NytoText.callout),
          if (actionLabel != null) ...[
            const SizedBox(height: NytoSpace.xl),
            NytoButton(
              label: actionLabel!,
              onPressed: onAction,
              size: NytoButtonSize.medium,
              expand: false,
            ),
          ],
          if (secondaryLabel != null) ...[
            const SizedBox(height: NytoSpace.xs),
            NytoButton.text(label: secondaryLabel!, onPressed: onSecondary),
          ],
        ],
      ),
    );
  }
}

/// Inline error banner. Shows the real message (e.g. Razorpay's) verbatim.
class NytoErrorBanner extends StatelessWidget {
  const NytoErrorBanner({
    super.key,
    required this.message,
    this.title,
    this.onDismiss,
    this.onRetry,
  });

  final String message;
  final String? title;
  final VoidCallback? onDismiss;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: NytoColors.danger.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(NytoRadius.input),
          border: Border.all(color: NytoColors.danger.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.error_outline_rounded,
                size: 20,
                color: NytoColors.danger,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: NytoText.bodyStrong.copyWith(
                        fontSize: 14,
                        color: NytoColors.danger,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  SelectableText(
                    message,
                    style: NytoText.footnote.copyWith(color: NytoColors.headline),
                  ),
                  if (onRetry != null)
                    Semantics(
                      button: true,
                      child: NytoPressable(
                        onTap: onRetry,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 44,
                            minWidth: 88,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1,
                            child: Text(
                              'Try again',
                              style: NytoText.label.copyWith(
                                color: NytoColors.danger,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                visualDensity: VisualDensity.compact,
                tooltip: 'Dismiss',
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: NytoColors.subtext,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Calm shimmer placeholder. Respects reduced motion.
class NytoSkeleton extends StatefulWidget {
  const NytoSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = NytoRadius.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<NytoSkeleton> createState() => _NytoSkeletonState();
}

class _NytoSkeletonState extends State<NytoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * 2 - 0.5;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1 + t * 2, 0),
              end: Alignment(t * 2, 0),
              colors: const [
                NytoColors.surfaceSoft,
                NytoColors.surfaceHighlight,
                NytoColors.surfaceSoft,
              ],
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Domain-shaped bits reused across screens
// ═══════════════════════════════════════════════════════════════════════════

/// Six seat dots: filled = taken, outlined = open.
class NytoSeatDots extends StatelessWidget {
  const NytoSeatDots({
    super.key,
    required this.capacity,
    required this.taken,
    this.onDark = false,
    this.size = 8,
  });

  final int capacity;
  final int taken;
  final bool onDark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final total = capacity.clamp(1, 12);
    final filled = taken.clamp(0, total);
    final on = onDark ? Colors.white : NytoColors.headline;
    final off = onDark
        ? Colors.white.withValues(alpha: 0.3)
        : NytoColors.borderStrong;
    return Semantics(
      label: '$filled of $total seats taken',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < total; i++)
            Container(
              width: size,
              height: size,
              margin: EdgeInsets.only(right: i == total - 1 ? 0 : size * 0.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? on : Colors.transparent,
                border: Border.all(color: i < filled ? on : off, width: 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

/// Icon in a soft rounded tile — settings rows, info lines, goals.
class NytoIconTile extends StatelessWidget {
  const NytoIconTile({
    super.key,
    required this.icon,
    this.size = 40,
    this.accent = false,
    this.color,
  });

  final IconData icon;
  final double size;

  /// Green tint instead of neutral grey.
  final bool accent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (accent ? NytoColors.cta : NytoColors.headline);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color != null
            ? color!.withValues(alpha: 0.1)
            : (accent ? NytoColors.ctaTint : NytoColors.surfaceSoft),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, size: size * 0.48, color: fg),
    );
  }
}

/// Icon + label + value line used in detail summaries (Where / When / Paid).
class NytoInfoRow extends StatelessWidget {
  const NytoInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        NytoIconTile(icon: icon, size: 38),
        const SizedBox(width: NytoSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: NytoText.caption),
              const SizedBox(height: 2),
              Text(value, style: NytoText.bodyStrong),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Snackbar helper — ink background, white text, from the theme.
void showNytoToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              size: 18,
              color: error ? const Color(0xFFF2A99F) : const Color(0xFF9CC4A6),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}
