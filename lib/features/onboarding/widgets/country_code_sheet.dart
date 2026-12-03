import 'package:flutter/material.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';

/// Searchable country-code sheet. Returns the chosen [CountryDial].
Future<CountryDial?> showCountryCodeSheet(
  BuildContext context, {
  required CountryDial selected,
}) {
  return showModalBottomSheet<CountryDial>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: NytoColors.headline.withValues(alpha: 0.4),
    builder: (ctx) => _CountrySheet(selected: selected),
  );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.selected});

  final CountryDial selected;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _query = '';

  List<CountryDial> get _matches {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return OnboardingOptions.countries;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return [
      for (final c in OnboardingOptions.countries)
        if (c.name.toLowerCase().contains(q) ||
            c.code.toLowerCase() == q ||
            (digits.isNotEmpty && c.dial.contains(digits)))
          c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, scroll) {
          return Container(
            decoration: const BoxDecoration(
              color: NytoColors.surfaceElevated,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(NytoRadius.sheet),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: NytoColors.borderStrong,
                    borderRadius: BorderRadius.circular(NytoRadius.pill),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text('Country code', style: NytoText.title2),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    textInputAction: TextInputAction.search,
                    style: NytoText.body,
                    decoration: const InputDecoration(
                      hintText: 'Search country or code',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: matches.isEmpty
                      ? ListView(
                          controller: scroll,
                          children: [
                            const SizedBox(height: NytoSpace.xxl),
                            NytoEmptyState(
                              icon: Icons.public_rounded,
                              title: 'No matches',
                              message:
                                  'We don’t support numbers from “${_query.trim()}” yet.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          itemCount: matches.length,
                          separatorBuilder: (_, __) =>
                              const NytoDivider(indent: 56),
                          itemBuilder: (_, i) {
                            final c = matches[i];
                            final isSelected = c.code == widget.selected.code &&
                                c.dial == widget.selected.dial;
                            return _CountryRow(
                              country: c,
                              selected: isSelected,
                              onTap: () => Navigator.pop(context, c),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow({
    required this.country,
    required this.selected,
    required this.onTap,
  });

  final CountryDial country;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${country.name}, ${country.dial}',
      excludeSemantics: true,
      onTap: onTap,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.99,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? NytoColors.ctaTint : Colors.transparent,
            borderRadius: BorderRadius.circular(NytoRadius.sm),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(country.flag, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  country.name,
                  style: NytoText.bodyStrong.copyWith(
                    color: selected ? NytoColors.ctaDeep : NytoColors.headline,
                  ),
                ),
              ),
              Text(
                country.dial,
                style: NytoText.mono.copyWith(
                  fontSize: 14,
                  color: selected ? NytoColors.ctaDeep : NytoColors.subtext,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 10),
                const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: NytoColors.cta,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
