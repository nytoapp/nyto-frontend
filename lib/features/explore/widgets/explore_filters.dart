import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';

/// Horizontally scrolling category pills.
class CategoryRibbon extends StatelessWidget {
  const CategoryRibbon({super.key, required this.selected, required this.onSelect});

  final DsCategory selected;
  final ValueChanged<DsCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
        clipBehavior: Clip.none,
        itemCount: DsCategory.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final c = DsCategory.values[i];
          return DsCategoryPill(category: c, active: c == selected, onTap: () => onSelect(c));
        },
      ),
    );
  }
}

/// Day · Price · Group type · Host type, each opening a picker sheet.
class SecondaryFilterBar extends StatelessWidget {
  const SecondaryFilterBar({super.key, required this.filters, required this.onChanged});

  final ExploreFilters filters;
  final ValueChanged<ExploreFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
        children: [
          DsFilterPill(
            label: filters.day?.label ?? 'Day',
            active: filters.day != null,
            onTap: () => _pick<DayFilter>(
              context,
              'Day',
              'All days',
              DayFilter.values,
              filters.day,
              (d) => d.label,
              (v) => onChanged(filters.copyWith(day: () => v)),
            ),
          ),
          const SizedBox(width: 8),
          DsFilterPill(
            label: filters.price?.label ?? 'Price',
            active: filters.price != null,
            onTap: () => _pick<PriceFilter>(
              context,
              'Price per spot',
              'Any price',
              PriceFilter.values,
              filters.price,
              (p) => p.label,
              (v) => onChanged(filters.copyWith(price: () => v)),
            ),
          ),
          const SizedBox(width: 8),
          DsFilterPill(
            label: filters.audience?.label ?? 'Group type',
            active: filters.audience != null,
            onTap: () => _pick<PlanAudience>(
              context,
              'Group type',
              'All groups',
              PlanAudience.values,
              filters.audience,
              (a) => a.label,
              (v) => onChanged(filters.copyWith(audience: () => v)),
            ),
          ),
          const SizedBox(width: 8),
          DsFilterPill(
            label: filters.hostType?.label ?? 'Host type',
            active: filters.hostType != null,
            onTap: () => _pick<PlanHostType>(
              context,
              'Host type',
              'All hosts',
              PlanHostType.values,
              filters.hostType,
              (h) => h.label,
              (v) => onChanged(filters.copyWith(hostType: () => v)),
            ),
          ),
          if (filters.hasSecondary) ...[
            const SizedBox(width: 4),
            TextButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                onChanged(filters.clearSecondary());
              },
              child: Text('Reset', style: DsText.labelSm.c(DsColors.terracotta)),
            ),
          ],
        ],
      ),
    );
  }

  static Future<void> _pick<T>(
    BuildContext context,
    String title,
    String anyLabel,
    List<T> options,
    T? current,
    String Function(T) label,
    ValueChanged<T?> onPicked,
  ) async {
    // Wrap so "any" (null) is distinguishable from a dismissed sheet.
    final picked = await showDsSheet<({T? value})>(
      context,
      title: title,
      builder: (ctx) => Column(
        children: [
          OptionRow(label: anyLabel, selected: current == null, onTap: () => Navigator.pop(ctx, (value: null))),
          for (final o in options) OptionRow(label: label(o), selected: o == current, onTap: () => Navigator.pop(ctx, (value: o))),
        ],
      ),
    );
    if (picked != null) onPicked(picked.value);
  }
}

/// One selectable row in a picker sheet.
class OptionRow extends StatelessWidget {
  const OptionRow({super.key, required this.label, required this.selected, required this.onTap, this.subtitle, this.trailing});

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        button: true,
        child: NytoPressable(
          onTap: onTap,
          scale: 0.985,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: selected ? DsColors.terracottaSoft : DsColors.card,
              borderRadius: BorderRadius.circular(DsRadius.md),
              border: Border.all(color: selected ? DsColors.terracotta : DsColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: DsText.label.c(
                          !enabled
                              ? DsColors.faint
                              : selected
                              ? DsColors.terracotta
                              : DsColors.ink,
                        ),
                      ),
                      if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: DsText.caption)],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
                if (selected) const Icon(LucideIcons.check, size: 18, color: DsColors.terracotta),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
