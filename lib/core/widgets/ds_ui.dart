import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/media/photo_upload.dart';
import 'package:nyto_app/core/theme/ds_mode.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';

export 'package:nyto_app/core/theme/ds_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Buttons
// ─────────────────────────────────────────────────────────────────────────────

enum DsButtonStyle { brand, ink, outline, soft, club, danger }

enum DsButtonSize { lg, md, sm }

class DsButton extends StatelessWidget {
  const DsButton(
    this.label, {
    super.key,
    required this.onTap,
    this.style = DsButtonStyle.ink,
    this.size = DsButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.expand = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onTap;
  final DsButtonStyle style;
  final DsButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final (double h, double px, TextStyle ts, double iconSize) = switch (size) {
      DsButtonSize.lg => (54.0, 24.0, DsText.button, 18.0),
      DsButtonSize.md => (44.0, 18.0, DsText.label.copyWith(fontWeight: FontWeight.w800), 16.0),
      DsButtonSize.sm => (36.0, 14.0, DsText.labelSm.copyWith(fontWeight: FontWeight.w800), 15.0),
    };
    Gradient? gradient;
    Color? fill;
    Color fg = Colors.white;
    Border? border;
    List<BoxShadow>? shadow;
    switch (style) {
      case DsButtonStyle.brand:
        gradient = DsGradients.brand;
        shadow = enabled && size == DsButtonSize.lg ? DsShadow.glow(DsColors.terracotta) : null;
      case DsButtonStyle.club:
        gradient = DsGradients.club;
      case DsButtonStyle.ink:
        fill = DsColors.ink;
        fg = DsColors.onInk;
      case DsButtonStyle.danger:
        fill = DsColors.danger;
      case DsButtonStyle.outline:
        fill = DsColors.card;
        fg = DsColors.ink;
        border = Border.all(color: DsColors.border);
      case DsButtonStyle.soft:
        fill = DsColors.cream;
        fg = DsColors.ink;
    }
    if (!enabled && !loading) {
      gradient = null;
      fill = DsColors.cream;
      fg = DsColors.faint;
      shadow = null;
    }
    final content = loading
        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: iconSize, color: fg), const SizedBox(width: 8)],
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts.c(fg)),
              ),
              if (trailingIcon != null) ...[const SizedBox(width: 6), Icon(trailingIcon, size: iconSize, color: fg)],
            ],
          );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: NytoPressable(
        onTap: enabled ? onTap : null,
        scale: 0.97,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: h,
          width: expand ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: px),
          decoration: BoxDecoration(
            color: fill,
            gradient: gradient,
            border: border,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            boxShadow: shadow,
          ),
          alignment: Alignment.center,
          child: content,
        ),
      ),
    );
  }
}

/// Quiet text action ("Change number", "Resend code"). Ink by default; dims
/// when [onPressed] is null. Keeps a 44px tap target.
class DsTextButton extends StatelessWidget {
  const DsTextButton({super.key, required this.label, required this.onPressed, this.icon, this.color});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = enabled ? (color ?? DsColors.ink) : DsColors.faint;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: NytoPressable(
        onTap: onPressed,
        scale: 0.97,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
                Text(
                  label,
                  style: DsText.label.c(fg).copyWith(decoration: TextDecoration.underline, decorationColor: fg.withValues(alpha: 0.35)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon button (back, share, bell). Optional red dot.
class DsIconButton extends StatelessWidget {
  const DsIconButton(this.icon, {super.key, required this.onTap, this.dot = false, this.filled = true, this.size = 40, this.tooltip});

  final IconData icon;
  final VoidCallback? onTap;
  final bool dot;
  final bool filled;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.92,
        // Small visual buttons still get a full-size finger target.
        child: SizedBox.square(
          dimension: size < minTapTarget ? minTapTarget : size,
          child: Center(child: _face()),
        ),
      ),
    );
  }

  /// Minimum touch target (Apple HIG 44pt; Material asks for 48dp).
  static const double minTapTarget = 44;

  Widget _face() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? DsColors.card : Colors.transparent,
        shape: BoxShape.circle,
        border: filled ? Border.all(color: DsColors.border) : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(icon, size: size * 0.46, color: DsColors.ink),
          if (dot)
            Positioned(
              top: size * 0.2,
              right: size * 0.22,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: DsColors.terracotta,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.6),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Pills & badges
// ─────────────────────────────────────────────────────────────────────────────

/// Category pill with a tinted icon disc. Fills with the category colour when active.
class DsCategoryPill extends StatelessWidget {
  const DsCategoryPill({super.key, required this.category, required this.active, required this.onTap});

  final DsCategory category;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = category;
    return Semantics(
      selected: active,
      button: true,
      label: c.label,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.95,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
          decoration: BoxDecoration(
            color: active ? c.color : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            border: Border.all(color: active ? c.color : DsColors.border),
            boxShadow: active
                ? DsShadow.glow(c.color).map((s) => s.copyWith(blurRadius: 16, spreadRadius: -6, offset: const Offset(0, 6))).toList()
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: active ? c.onColor.withValues(alpha: 0.22) : c.soft, shape: BoxShape.circle),
                child: Icon(c.icon, size: 16, color: active ? c.onColor : c.text),
              ),
              const SizedBox(width: 8),
              Text(c.label, style: DsText.label.c(active ? c.onColor : DsColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Secondary filter pill with a chevron ("Day ▾"). Dark when a value is set.
class DsFilterPill extends StatelessWidget {
  const DsFilterPill({super.key, required this.label, required this.active, required this.onTap, this.dropdown = true});

  final String label;
  final bool active;
  final VoidCallback onTap;

  /// Shows a chevron: true when tapping opens a menu, false for a plain choice.
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    final fg = active ? DsColors.onInk : DsColors.ink;
    return NytoPressable(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? DsColors.ink : DsColors.card,
          borderRadius: BorderRadius.circular(DsRadius.pill),
          border: Border.all(color: active ? DsColors.ink : DsColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: DsText.labelSm.c(fg)),
            if (dropdown) ...[const SizedBox(width: 4), Icon(LucideIcons.chevronDown, size: 15, color: fg.withValues(alpha: 0.7))],
          ],
        ),
      ),
    );
  }
}

/// Small solid badge ("Dining", "★ NYTO Original").
class DsBadge extends StatelessWidget {
  const DsBadge(this.text, {super.key, this.color, this.fg, this.icon, this.trailing});

  /// Tinted badge (soft background, coloured text).
  const DsBadge.soft(this.text, {super.key, required this.color, required this.fg, this.icon, this.trailing});

  final String text;
  final Color? color;
  final Color? fg;
  final IconData? icon;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? DsColors.ink;
    final fg = this.fg ?? DsColors.onInk;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(DsRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(fg)),
          ),
          if (trailing != null) ...[const SizedBox(width: 2), Icon(trailing, size: 13, color: fg)],
        ],
      ),
    );
  }
}

/// Frosted dark pill that sits on photos ("~19 min", "Opens in 10h").
class DsGlassPill extends StatelessWidget {
  const DsGlassPill(this.text, {super.key, this.icon, this.iconColor = DsColors.dateGold});

  final String text;
  final IconData? icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(DsRadius.pill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          color: const Color(0x9418181B),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 12, color: iconColor), const SizedBox(width: 4)],
              Text(text, style: DsText.micro.c(Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Layout pieces
// ─────────────────────────────────────────────────────────────────────────────

/// Eyebrow + serif title (+ optional subtitle and trailing action).
class DsSectionHeader extends StatelessWidget {
  const DsSectionHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.eyebrowColor = DsColors.terracotta,
    this.eyebrowIcon,
    this.subtitle,
    this.trailing,
    this.hero = false,
  });

  final String eyebrow;
  final String title;
  final Color eyebrowColor;
  final IconData? eyebrowIcon;
  final String? subtitle;
  final Widget? trailing;

  /// Uses the large screen-title size.
  final bool hero;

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
                  if (eyebrowIcon != null) ...[Icon(eyebrowIcon, size: 13, color: eyebrowColor), const SizedBox(width: 5)],
                  Flexible(child: Text(eyebrow.toUpperCase(), style: DsText.eyebrow.c(eyebrowColor))),
                ],
              ),
              SizedBox(height: hero ? 4 : 3),
              hero
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(title, maxLines: 1, style: DsText.hero),
                    )
                  : Text(title, style: DsText.title3),
              if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: DsText.caption)],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// White rounded card with hairline and soft shadow.
class DsCard extends StatelessWidget {
  const DsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = DsRadius.lg,
    this.color,
    this.borderColor,
    this.shadow = DsShadow.xs,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final List<BoxShadow>? shadow;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    Widget box = Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: color ?? DsColors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? DsColors.border),
        boxShadow: shadow,
      ),
      child: child,
    );
    if (onTap != null) box = NytoPressable(onTap: onTap, scale: 0.985, child: box);
    return box;
  }
}

/// Coloured strip on a soft tint ("✓ Crowd confirmed (5/4 min)   Cover + 1 drink").
class DsInfoStrip extends StatelessWidget {
  const DsInfoStrip({super.key, required this.category, required this.left, this.right});

  final DsCategory category;
  final String left;
  final String? right;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: category.soft, borderRadius: BorderRadius.circular(DsRadius.md)),
      child: Row(
        children: [
          Expanded(
            child: Text(left, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.labelSm.c(category.text)),
          ),
          if (right != null) ...[const SizedBox(width: 8), Text(right!, maxLines: 1, style: DsText.labelSm)],
        ],
      ),
    );
  }
}

/// Overlapping initials ("R A +5").
class DsAvatarStack extends StatelessWidget {
  const DsAvatarStack({super.key, required this.initials, this.extra = 0, this.size = 28});

  final List<String> initials;
  final int extra;
  final double size;

  static const _palette = [DsColors.terracotta, DsColors.violet, DsColors.emerald, DsColors.amber, DsColors.magenta];

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      for (var i = 0; i < initials.length; i++) _dot(initials[i], _palette[i % _palette.length]),
      if (extra > 0) _dot('+$extra', DsColors.emerald),
    ];
    return SizedBox(
      height: size,
      width: items.isEmpty ? 0 : size + (items.length - 1) * size * 0.7,
      child: Stack(
        children: [for (var i = 0; i < items.length; i++) Positioned(left: i * size * 0.7, child: items[i])],
      ),
    );
  }

  Widget _dot(String t, Color c) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: c,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Text(t, style: DsText.micro.copyWith(fontSize: t.length > 2 ? 10 : 12).c(Colors.white)),
  );
}

/// Pill-shaped segmented control with a sliding dark thumb and optional count badges.
class DsSegmented extends StatelessWidget {
  const DsSegmented({super.key, required this.items, required this.index, required this.onChanged, this.badges = const {}});

  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;
  final Map<int, int> badges;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DsColors.card,
        borderRadius: BorderRadius.circular(DsRadius.pill),
        border: Border.all(color: DsColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                left: w * index,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(color: DsColors.ink, borderRadius: BorderRadius.circular(DsRadius.pill)),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (i == index) return;
                            HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  style: DsText.labelSm.c(i == index ? DsColors.onInk : DsColors.muted),
                                  child: Text(items[i]),
                                ),
                                if ((badges[i] ?? 0) > 0) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: DsColors.terracotta,
                                      borderRadius: BorderRadius.circular(DsRadius.pill),
                                    ),
                                    child: Text('${badges[i]}', style: DsText.micro.copyWith(fontSize: 11).c(Colors.white)),
                                  ),
                                ],
                              ],
                            ),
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

/// Selection dot used in option rows (radio or check style).
class DsSelectDot extends StatelessWidget {
  const DsSelectDot({super.key, required this.selected, this.color = DsColors.terracotta, this.check = false});

  final bool selected;
  final Color color;
  final bool check;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? color : Colors.transparent,
        border: Border.all(color: selected ? color : DsColors.borderStrong, width: 1.6),
      ),
      child: selected
          ? (check
                ? const Icon(LucideIcons.check, size: 13, color: Colors.white)
                : Center(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    ),
                  ))
          : null,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Photos & loading
// ─────────────────────────────────────────────────────────────────────────────

/// Photo from a URL or bundled asset, with a warm placeholder and a soft fade-in.
class DsPhoto extends StatelessWidget {
  const DsPhoto(this.src, {super.key, this.fit = BoxFit.cover, this.category});

  final String? src;
  final BoxFit fit;

  /// Tints the placeholder when the photo is missing or still loading.
  final DsCategory? category;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: category == null ? [DsColors.cream, DsColors.border] : [category!.soft, category!.color.withValues(alpha: 0.35)],
        ),
      ),
      child: category == null ? null : Center(child: Icon(category!.icon, size: 30, color: category!.color.withValues(alpha: 0.55))),
    );
    var s = src;
    if (s == null || s.isEmpty) return placeholder;
    // Server-side keys for bundled photos: asset://explore/x.jpg → assets/explore/x.jpg
    if (s.startsWith('asset://')) s = 'assets/${s.substring(8)}';
    // Photos members uploaded: media://id → the API's /media/id.
    if (s.startsWith(PhotoUpload.scheme)) s = PhotoUpload.urlOf(s);
    Widget frame(BuildContext _, Widget child, int? frame, bool sync) {
      if (sync) return child;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          placeholder,
          AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 360), curve: Curves.easeOut, child: child),
        ],
      );
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    return s.startsWith('http')
        ? Image.network(s, fit: fit, frameBuilder: frame, cacheWidth: (900 * dpr / 2.6).round(), errorBuilder: (_, __, ___) => placeholder)
        : Image.asset(s, fit: fit, frameBuilder: frame, errorBuilder: (_, __, ___) => placeholder);
  }
}

/// Shimmering placeholder block, shaped like the content it stands in for.
///
/// Two rules make loading feel like motion rather than waiting:
/// * It stays invisible for [DsSkeleton.revealDelay]. A fast load never shows
///   a placeholder at all; the content simply arrives.
/// * Every block on screen shares one clock, so the warm shimmer sweeps across
///   the whole layout as a single wave instead of each block pulsing alone.
class DsSkeleton extends StatefulWidget {
  const DsSkeleton({super.key, this.width, this.height = 16, this.radius = 10});

  final double? width;
  final double height;
  final double radius;

  /// How long a load may take before a placeholder shows.
  static const revealDelay = Duration(milliseconds: 280);

  static const _period = Duration(milliseconds: 1500);
  static final Stopwatch _clock = Stopwatch()..start();

  @override
  State<DsSkeleton> createState() => _DsSkeletonState();
}

class _DsSkeletonState extends State<DsSkeleton> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));
  Timer? _reveal;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _reveal = Timer(DsSkeleton.revealDelay, () {
      if (!mounted) return;
      setState(() => _shown = true);
      _ticker.start();
    });
  }

  @override
  void dispose() {
    _reveal?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final period = DsSkeleton._period.inMicroseconds;
    final phase = (DsSkeleton._clock.elapsedMicroseconds % period) / period;
    // Offset by the block's place on screen so the wave travels left → right.
    final box = context.findRenderObject() as RenderBox?;
    final x = box != null && box.hasSize ? box.localToGlobal(Offset.zero).dx : 0.0;
    final width = MediaQuery.sizeOf(context).width;
    final t = phase * 3 - 1 - (x / width) * 0.6;
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(t - 1, 0),
            end: Alignment(t + 1, 0),
            colors: DsMode.isDark
                ? const [Color(0xFF1A1A22), Color(0xFF26222A), Color(0xFF1A1A22)]
                : const [Color(0xFFEFE8DC), Color(0xFFFBEEE7), Color(0xFFEFE8DC)],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Screen chrome
// ─────────────────────────────────────────────────────────────────────────────

/// Top bar for pushed screens: back, centred title/subtitle, optional action.
class DsTopBar extends StatelessWidget {
  const DsTopBar({super.key, this.title, this.subtitle, this.titleWidget, this.action, this.onBack});

  final String? title;
  final String? subtitle;
  final Widget? titleWidget;
  final Widget? action;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    // A cream bar sits under the status bar: keep its icons dark. Unsized, so
    // it still applies when a screen places the bar inside a SafeArea (below
    // the status bar). Otherwise the previous screen's white icons (from a
    // photo header) would stay on, invisible on cream.
    return AnnotatedRegion<SystemUiOverlayStyle>(value: DsSystemUi.onLight, sized: false, child: _bar(context));
  }

  Widget _bar(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 6, 12, 8),
      decoration: BoxDecoration(
        color: DsColors.canvas,
        border: Border(bottom: BorderSide(color: DsColors.border)),
      ),
      child: Row(
        children: [
          DsIconButton(LucideIcons.arrowLeft, filled: false, tooltip: 'Back', onTap: onBack ?? () => Navigator.of(context).maybePop()),
          Expanded(
            child:
                titleWidget ??
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.labelSm.copyWith(fontWeight: FontWeight.w800),
                      ),
                    if (subtitle != null)
                      Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(DsColors.muted)),
                  ],
                ),
          ),
          SizedBox(width: 40, child: action),
        ],
      ),
    );
  }
}

/// Sticky footer bar: price summary on the left, action on the right.
class DsActionBar extends StatelessWidget {
  const DsActionBar({super.key, this.leading, required this.action});

  final Widget? leading;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: DsColors.card,
        border: Border(top: BorderSide(color: DsColors.border)),
      ),
      child: Row(
        children: [
          if (leading != null) ...[Expanded(child: leading!), const SizedBox(width: 12)],
          if (leading == null) Expanded(child: action) else action,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sheets & toasts
// ─────────────────────────────────────────────────────────────────────────────

/// Bottom sheet with handle, serif title, close button and safe-area padding.
Future<T?> showDsSheet<T>(BuildContext context, {String? title, String? subtitle, required WidgetBuilder builder, bool scrollable = true}) {
  // Read the phone's button bar here: inside the sheet the safe area has
  // already been removed, so content would sit under the buttons.
  final systemBottom = MediaQuery.viewPaddingOf(context).bottom;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: DsColors.canvas,
    barrierColor: const Color(0x8018181B),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(DsRadius.sheet))),
    builder: (ctx) {
      final body = Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + systemBottom + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: DsColors.borderStrong, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 14),
            if (title != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(title, style: DsText.title2)),
                  const SizedBox(width: 12),
                  DsIconButton(LucideIcons.x, size: 34, tooltip: 'Close', onTap: () => Navigator.of(ctx).pop()),
                ],
              ),
            if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle, style: DsText.callout)],
            if (title != null || subtitle != null) const SizedBox(height: 16),
            // Non-scrolling sheets get a bounded height so their content can
            // hold its own scroll view (with a pinned button below it).
            if (scrollable) Builder(builder: builder) else Flexible(child: Builder(builder: builder)),
          ],
        ),
      );
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
        child: scrollable ? SingleChildScrollView(child: body) : body,
      );
    },
  );
}

/// Dark pill toast that drops in from the top, as in the reference.
void showDsToast(BuildContext context, String message, {IconData? icon}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _DsToast(message: message, icon: icon, onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _DsToast extends StatefulWidget {
  const _DsToast({required this.message, required this.onDone, this.icon});

  final String message;
  final IconData? icon;
  final VoidCallback onDone;

  @override
  State<_DsToast> createState() => _DsToastState();
}

class _DsToastState extends State<_DsToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  @override
  void initState() {
    super.initState();
    HapticFeedback.lightImpact();
    _c.forward();
    Future.delayed(const Duration(milliseconds: 2600), () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Problem icons read as warnings, not successes; soft red stays legible on ink.
  static final _problemIcons = <IconData>{
    LucideIcons.circleAlert,
    LucideIcons.triangleAlert,
    LucideIcons.circleX,
    LucideIcons.ban,
    LucideIcons.wifiOff,
  };

  static Color _iconColor(IconData? icon) {
    if (icon == null || icon == LucideIcons.circleCheck || icon == LucideIcons.check) return DsColors.emerald;
    if (_problemIcons.contains(icon)) return const Color(0xFFF87171);
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 10,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(a),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: DsColors.panel,
                    borderRadius: BorderRadius.circular(DsRadius.pill),
                    boxShadow: DsShadow.lift,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.icon ?? LucideIcons.circleCheck, size: 16, color: _iconColor(widget.icon)),
                      const SizedBox(width: 8),
                      Flexible(child: Text(widget.message, style: DsText.labelSm.c(Colors.white))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
