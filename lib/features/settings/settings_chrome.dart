import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_glass.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Shared chrome for Profile and every settings sub-screen: circular back,
/// centred serif title, grouped white rows with tinted icon tiles.
///
/// Public API (kept source-compatible): [SettingsPageScaffold],
/// [SettingsSectionLabel], [SettingsGlassGroup], [SettingsNavRow],
/// [SettingsPrimaryButton], [openSettingsPage].
///
/// Additions: [SettingsIntro], [SettingsNote], [SettingsToggleRow],
/// [SettingsChoiceRow], [settingsMotion].
class SettingsPageScaffold extends StatelessWidget {
  const SettingsPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.footer,
    this.actions,
    this.showBack = true,
  });

  final String title;
  final Widget child;

  /// Sticky bottom area — usually the one primary button.
  final Widget? footer;
  final List<Widget>? actions;
  final bool showBack;

  static const double _sideSlot = 44;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: NytoColors.ground,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: NytoColors.ground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const NytoAmbientField(),
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NytoSpace.sm,
                      NytoSpace.xxs,
                      NytoSpace.sm,
                      NytoSpace.xxs,
                    ),
                    child: SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          if (showBack)
                            const NytoBackButton()
                          else
                            const SizedBox(width: _sideSlot),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                title,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NytoText.title3,
                              ),
                            ),
                          ),
                          if (actions != null && actions!.isNotEmpty)
                            ...actions!
                          else
                            const SizedBox(width: _sideSlot),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: child),
                  if (footer != null)
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: NytoColors.ground,
                        border: Border(
                          top: BorderSide(color: NytoColors.border),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          NytoSpace.gutter,
                          NytoSpace.sm,
                          NytoSpace.gutter,
                          NytoSpace.sm,
                        ),
                        child: footer,
                      ),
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

/// Serif page intro under the top bar: optional eyebrow, title, one line.
class SettingsIntro extends StatelessWidget {
  const SettingsIntro({
    super.key,
    required this.title,
    this.body,
    this.eyebrow,
  });

  final String title;
  final String? body;
  final String? eyebrow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NytoSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[
            Text(
              eyebrow!.toUpperCase(),
              style: NytoText.eyebrow.on(NytoColors.subtext),
            ),
            const SizedBox(height: NytoSpace.xs),
          ],
          Semantics(
            header: true,
            child: Text(title, style: NytoText.title2),
          ),
          if (body != null) ...[
            const SizedBox(height: NytoSpace.xs),
            Text(body!, style: NytoText.callout),
          ],
        ],
      ),
    );
  }
}

/// Small caps label above a group of rows.
class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(NytoSpace.xxs, 0, NytoSpace.xxs, 10),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          // Subtext (not muted) keeps 11px caps above 4.5:1 on linen.
          style: NytoText.eyebrow.on(NytoColors.subtext),
        ),
      ),
    );
  }
}

/// Soft green info card for honest notes ("saved on this device").
class SettingsNote extends StatelessWidget {
  const SettingsNote({
    super.key,
    required this.text,
    this.title,
    this.icon = Icons.info_outline_rounded,
  });

  final String text;
  final String? title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      decoration: BoxDecoration(
        color: NytoColors.ctaTint,
        borderRadius: BorderRadius.circular(NytoRadius.input),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: NytoColors.ctaDeep),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: NytoText.label.copyWith(
                      fontSize: 14,
                      color: NytoColors.ctaDeep,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  text,
                  style: NytoText.footnote.copyWith(
                    fontWeight: FontWeight.w400,
                    color: NytoColors.ctaDeep,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// White grouped card. Rows sit edge to edge so their press highlight
/// reaches the rounded corners; hairlines start after the icon tile.
class SettingsGlassGroup extends StatelessWidget {
  const SettingsGlassGroup({
    super.key,
    required this.children,
    this.dividerIndent = 68,
  });

  final List<Widget> children;

  /// Left inset of the hairline between rows (68 = after the icon tile).
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NytoColors.surfaceElevated,
        borderRadius: BorderRadius.circular(NytoRadius.card),
        border: Border.all(color: NytoColors.border),
        boxShadow: NytoShadow.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NytoRadius.card - 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                NytoDivider(indent: dividerIndent),
            ],
          ],
        ),
      ),
    );
  }
}

/// Row press feedback for grouped lists: a quiet surface highlight (Apple
/// Settings style) instead of scaling the row inside its card.
class _RowPressable extends StatefulWidget {
  const _RowPressable({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_RowPressable> createState() => _RowPressableState();
}

class _RowPressableState extends State<_RowPressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      child: AnimatedContainer(
        duration: settingsMotion(context, const Duration(milliseconds: 150)),
        curve: Curves.easeOutCubic,
        color: _down ? NytoColors.surfaceSoft : Colors.transparent,
        child: widget.child,
      ),
    );
  }
}

/// Navigation row: tinted icon tile, label, optional subtitle / value,
/// chevron. [destructive] paints the label and tile in danger red.
class SettingsNavRow extends StatelessWidget {
  const SettingsNavRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.iconColor,
    this.value,
    this.destructive = false,
    this.showChevron = true,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Overrides the tile colour. Leave null for the forest-green tint.
  final Color? iconColor;

  /// Short right-aligned value ("English").
  final String? value;
  final bool destructive;
  final bool showChevron;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tileColor = destructive ? NytoColors.danger : iconColor;
    final labelColor = destructive ? NytoColors.danger : NytoColors.headline;
    return Semantics(
      button: true,
      enabled: enabled,
      label: [label, ?subtitle, ?value].join(', '),
      excludeSemantics: true,
      child: _RowPressable(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  NytoIconTile(
                    icon: icon,
                    size: 38,
                    accent: tileColor == null,
                    color: tileColor,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NytoText.bodyStrong.on(labelColor),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.footnote.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (value != null) ...[
                    const SizedBox(width: NytoSpace.xs),
                    Text(value!, style: NytoText.callout),
                  ],
                  if (trailing != null) ...[
                    const SizedBox(width: NytoSpace.xs),
                    trailing!,
                  ],
                  if (showChevron) ...[
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: NytoColors.muted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// On/off row using the theme's switch. The whole row toggles.
class SettingsToggleRow extends StatelessWidget {
  const SettingsToggleRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return MergeSemantics(
      child: _RowPressable(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                children: [
                  NytoIconTile(icon: icon, size: 38, accent: true),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label, style: NytoText.bodyStrong),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: NytoText.footnote.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: NytoSpace.xs),
                  Switch.adaptive(
                    value: value,
                    onChanged: onChanged,
                    activeTrackColor: NytoColors.cta,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Single-choice row (language, city). Selected shows a forest check;
/// unavailable options carry a "Soon" tag and stay readable.
class SettingsChoiceRow extends StatelessWidget {
  const SettingsChoiceRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.available = true,
    this.unavailableLabel = 'Soon',
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final bool available;
  final String unavailableLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: available,
      label: [
        label,
        ?subtitle,
        if (!available) 'not available yet',
      ].join(', '),
      excludeSemantics: true,
      child: _RowPressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: NytoText.bodyStrong.on(
                          available ? NytoColors.headline : NytoColors.subtext,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: NytoText.footnote.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: NytoSpace.sm),
                if (!available)
                  NytoTag(
                    unavailableLabel,
                    tone: NytoTagTone.outline,
                    dense: true,
                  )
                else
                  AnimatedSwitcher(
                    duration: settingsMotion(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_circle_rounded,
                            key: ValueKey('on'),
                            size: 24,
                            color: NytoColors.cta,
                          )
                        : const Icon(
                            Icons.radio_button_unchecked_rounded,
                            key: ValueKey('off'),
                            size: 24,
                            color: NytoColors.borderStrong,
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsPrimaryButton extends StatelessWidget {
  const SettingsPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return NytoButton(
      label: label,
      loading: loading,
      onPressed: enabled ? onPressed : null,
    );
  }
}

/// [base] normally, zero when the user asked the OS to reduce motion.
Duration settingsMotion(BuildContext context, Duration base) {
  return MediaQuery.maybeDisableAnimationsOf(context) ?? false
      ? Duration.zero
      : base;
}

/// Pushes a settings page with a short fade + 4% slide (260ms easeOutCubic).
/// Instant when reduced motion is on.
Future<T?> openSettingsPage<T>(BuildContext context, Widget page) {
  final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      pageBuilder: (_, animation, __) => page,
      transitionsBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
      transitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 260),
      reverseTransitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 200),
    ),
  );
}
