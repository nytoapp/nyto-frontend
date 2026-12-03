import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Client-side filter state mapped to `/tables` query params.
class HomeTableFilters {
  const HomeTableFilters({
    this.tableType,
    this.priceMin,
    this.priceMax,
    this.day,
    this.paymentType,
    this.tableTypeLabel = 'Table type',
    this.priceLabel = 'Price',
    this.dayLabel = 'Day',
    this.paymentLabel = 'Payment',
  });

  final String? tableType;
  final int? priceMin;
  final int? priceMax;
  final String? day;
  final String? paymentType;
  final String tableTypeLabel;
  final String priceLabel;
  final String dayLabel;
  final String paymentLabel;

  bool get hasActiveFilters =>
      tableType != null ||
      priceMin != null ||
      priceMax != null ||
      day != null ||
      dayLabel == 'Next 2-3 days' ||
      dayLabel == 'This weekend' ||
      paymentType != null;

  HomeTableFilters copyWith({
    String? tableType,
    bool clearTableType = false,
    int? priceMin,
    bool clearPriceMin = false,
    int? priceMax,
    bool clearPriceMax = false,
    String? day,
    bool clearDay = false,
    String? paymentType,
    bool clearPaymentType = false,
    String? tableTypeLabel,
    String? priceLabel,
    String? dayLabel,
    String? paymentLabel,
  }) {
    return HomeTableFilters(
      tableType: clearTableType ? null : (tableType ?? this.tableType),
      priceMin: clearPriceMin ? null : (priceMin ?? this.priceMin),
      priceMax: clearPriceMax ? null : (priceMax ?? this.priceMax),
      day: clearDay ? null : (day ?? this.day),
      paymentType:
          clearPaymentType ? null : (paymentType ?? this.paymentType),
      tableTypeLabel: tableTypeLabel ?? this.tableTypeLabel,
      priceLabel: priceLabel ?? this.priceLabel,
      dayLabel: dayLabel ?? this.dayLabel,
      paymentLabel: paymentLabel ?? this.paymentLabel,
    );
  }
}

class HomeTableFiltersBar extends StatelessWidget {
  const HomeTableFiltersBar({
    super.key,
    required this.filters,
    required this.onChanged,
  });

  final HomeTableFilters filters;
  final ValueChanged<HomeTableFilters> onChanged;

  Future<void> _pickTableType(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => _FilterSheet(
        title: 'Table type',
        options: const [
          ('All types', 'ALL'),
          ('Weekly', 'WEEKLY'),
          ('Women-Led', 'WOMEN_LED'),
          ('Couples', 'COUPLES'),
          ('Singles', 'SINGLES'),
        ],
        selected: filters.tableType ?? 'ALL',
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'ALL') {
      onChanged(
        filters.copyWith(
          clearTableType: true,
          tableTypeLabel: 'Table type',
        ),
      );
      return;
    }
    final label = switch (choice) {
      'WOMEN_LED' => 'Women-Led',
      'COUPLES' => 'Couples',
      'SINGLES' => 'Singles',
      _ => 'Weekly',
    };
    onChanged(
      filters.copyWith(tableType: choice, tableTypeLabel: label),
    );
  }

  Future<void> _pickPrice(BuildContext context) async {
    final selectedKey = switch (filters.priceLabel) {
      'Under ₹1,000' => 'under_1000',
      '₹1,000 – ₹1,200' => 'mid',
      'Over ₹1,200' => 'over_1200',
      _ => 'any',
    };
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => _FilterSheet(
        title: 'Price per seat',
        options: const [
          ('Any price', 'any'),
          ('Under ₹1,000', 'under_1000'),
          ('₹1,000 – ₹1,200', 'mid'),
          ('Over ₹1,200', 'over_1200'),
        ],
        selected: selectedKey,
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'under_1000':
        onChanged(
          filters.copyWith(
            priceMin: null,
            clearPriceMin: true,
            priceMax: 999,
            priceLabel: 'Under ₹1,000',
          ),
        );
      case 'mid':
        onChanged(
          filters.copyWith(
            priceMin: 1000,
            priceMax: 1200,
            priceLabel: '₹1,000 – ₹1,200',
          ),
        );
      case 'over_1200':
        onChanged(
          filters.copyWith(
            priceMin: 1201,
            clearPriceMax: true,
            priceMax: null,
            priceLabel: 'Over ₹1,200',
          ),
        );
      default:
        onChanged(
          filters.copyWith(
            clearPriceMin: true,
            clearPriceMax: true,
            priceLabel: 'Any price',
          ),
        );
    }
  }

  Future<void> _pickDay(BuildContext context) async {
    final selectedKey = switch (filters.dayLabel) {
      'Today' => 'today',
      'Next 2-3 days' => 'next',
      'This weekend' => 'weekend',
      'All days' => 'any',
      _ => 'any',
    };
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => _FilterSheet(
        title: 'Day',
        options: const [
          ('All days', 'any'),
          ('Today', 'today'),
          ('Next 2-3 days', 'next'),
          ('This weekend', 'weekend'),
        ],
        selected: selectedKey,
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'today') {
      final now = DateTime.now();
      final iso =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      onChanged(filters.copyWith(day: iso, dayLabel: 'Today'));
      return;
    }
    if (choice == 'next') {
      onChanged(filters.copyWith(clearDay: true, dayLabel: 'Next 2-3 days'));
      return;
    }
    if (choice == 'weekend') {
      onChanged(filters.copyWith(clearDay: true, dayLabel: 'This weekend'));
      return;
    }
    onChanged(filters.copyWith(clearDay: true, dayLabel: 'All days'));
  }

  Future<void> _pickPayment(BuildContext context) async {
    final selectedKey = filters.paymentType ?? 'ALL';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => _FilterSheet(
        title: 'Payment type',
        options: const [
          ('All', 'ALL'),
          ('All-inclusive', 'ALL_INCLUSIVE'),
          ('Pay your own bill', 'PAY_OWN_BILL'),
        ],
        selected: selectedKey,
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'ALL') {
      onChanged(
        filters.copyWith(
          clearPaymentType: true,
          paymentLabel: 'Payment',
        ),
      );
      return;
    }
    final label = choice == 'PAY_OWN_BILL' ? 'Pay your own' : 'All-inclusive';
    onChanged(
      filters.copyWith(paymentType: choice, paymentLabel: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayActive = filters.day != null ||
        filters.dayLabel == 'Next 2-3 days' ||
        filters.dayLabel == 'This weekend';
    final chips = <Widget>[
      if (filters.hasActiveFilters)
        NytoChip(
          label: 'Clear',
          icon: Icons.close_rounded,
          selected: false,
          onTap: () => onChanged(const HomeTableFilters()),
        ),
      NytoChip(
        label: filters.tableTypeLabel,
        selected: filters.tableType != null,
        trailingIcon: Icons.expand_more_rounded,
        onTap: () => _pickTableType(context),
      ),
      NytoChip(
        label: dayActive ? filters.dayLabel : 'Day',
        selected: dayActive,
        trailingIcon: Icons.expand_more_rounded,
        onTap: () => _pickDay(context),
      ),
      NytoChip(
        label: filters.priceMin != null || filters.priceMax != null
            ? filters.priceLabel
            : 'Price',
        selected: filters.priceMin != null || filters.priceMax != null,
        trailingIcon: Icons.expand_more_rounded,
        onTap: () => _pickPrice(context),
      ),
      NytoChip(
        label: filters.paymentLabel,
        selected: filters.paymentType != null,
        trailingIcon: Icons.expand_more_rounded,
        onTap: () => _pickPayment(context),
      ),
    ];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: NytoSpace.xs),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }
}

/// Single-choice bottom sheet: serif title, roomy rows, green check.
class _FilterSheet extends StatelessWidget {
  const _FilterSheet({
    required this.title,
    required this.options,
    required this.selected,
  });

  final String title;
  final List<(String, String)> options;
  final String selected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          NytoSpace.sm,
          NytoSpace.gutter,
          NytoSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: NytoColors.borderStrong,
                  borderRadius: BorderRadius.circular(NytoRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: NytoSpace.lg),
            Text(title, style: NytoText.title2),
            const SizedBox(height: NytoSpace.sm),
            for (final (label, value) in options)
              Semantics(
                button: true,
                selected: selected == value,
                child: InkWell(
                  borderRadius: BorderRadius.circular(NytoRadius.sm),
                  onTap: () => Navigator.of(context).pop(value),
                  child: SizedBox(
                    height: 54,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: selected == value
                                ? NytoText.bodyStrong
                                : NytoText.body,
                          ),
                        ),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected == value
                                ? NytoColors.cta
                                : Colors.transparent,
                            border: Border.all(
                              color: selected == value
                                  ? NytoColors.cta
                                  : NytoColors.borderStrong,
                              width: 1.5,
                            ),
                          ),
                          child: selected == value
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
