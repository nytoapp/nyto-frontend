import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/widgets/onboarding_chrome.dart';

/// Interests, picked the way the best social apps do it: a big, warm
/// catalogue of emoji chips by theme, a search, and a tray that fills with
/// your five picks as you go.
class InterestsStep extends StatefulWidget {
  const InterestsStep({
    super.key,
    required this.data,
    required this.onContinue,
  });

  final OnboardingData data;
  final VoidCallback onContinue;

  @override
  State<InterestsStep> createState() => _InterestsStepState();
}

typedef _Item = ({String id, String label, String emoji});

class _InterestsStepState extends State<InterestsStep> {
  static const _max = OnboardingData.maxInterests;
  static const _preview = 9;

  final _search = TextEditingController();
  final _expanded = <String>{};
  String _query = '';

  late final Map<String, _Item> _byId = {
    for (final g in interestCatalog)
      for (final i in g.items) i.id: i,
  };

  Set<String> get _picked => widget.data.interests;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    if (_picked.contains(id)) {
      HapticFeedback.selectionClick();
      setState(() => _picked.remove(id));
      return;
    }
    if (_picked.length >= _max) {
      HapticFeedback.mediumImpact();
      showNytoToast(context, 'Five is the limit. Tap one above to swap it.');
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _picked.add(id));
  }

  @override
  Widget build(BuildContext context) {
    final count = _picked.length;
    final can = count > 0;

    return OnboardingScaffold(
      step: 8,
      totalSteps: OnboardingData.totalSteps,
      footer: NytoPrimaryButton(
        label: count == 0
            ? 'Pick at least one'
            : count < _max
                ? 'Continue · $count picked'
                : 'Continue',
        enabled: can,
        onPressed: can ? widget.onContinue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OnboardingTitle(
            'What are you into?',
            subtitle: 'Pick five that feel most like you. We seat you with '
                'people who share them.',
          ),
          const SizedBox(height: NytoSpace.md),
          NytoReveal(index: 2, child: _tray()),
          const SizedBox(height: NytoSpace.md),
          NytoReveal(index: 3, child: _searchField()),
          const SizedBox(height: NytoSpace.xs),
          Expanded(
            child: ShaderMask(
              // Soft fade where the list meets the search bar.
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.white],
                stops: [0, 0.04],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: _query.isEmpty ? _groups() : _results(),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tray of picks ──────────────────────────────────────────────────────

  Widget _tray() {
    final count = _picked.length;
    return Semantics(
      liveRegion: true,
      label: '$count of $_max picked',
      child: Row(
        children: [
          for (var i = 0; i < _max; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _slot(i < count ? _byId[_picked.elementAt(i)] : null, i + 1),
          ],
          const Spacer(),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              count == _max ? 'All set' : '$count of $_max',
              key: ValueKey(count),
              style: NytoText.callout.copyWith(
                color: count == _max ? NytoColors.cta : NytoColors.subtext,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _slot(_Item? item, int n) {
    return GestureDetector(
      onTap: item == null ? null : () => _toggle(item.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: item == null ? Colors.transparent : NytoColors.ctaTint,
          border: Border.all(
            color: item == null ? NytoColors.borderStrong : NytoColors.cta,
            width: item == null ? 1.2 : 1.6,
          ),
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (c, a) => ScaleTransition(
            scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
            child: c,
          ),
          child: item == null
              ? Text(
                  '$n',
                  key: ValueKey('empty$n'),
                  style: NytoText.caption.copyWith(
                    color: NytoColors.borderStrong,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : Text(
                  item.emoji,
                  key: ValueKey(item.id),
                  style: const TextStyle(fontSize: 22),
                ),
        ),
      ),
    );
  }

  // ── Search ─────────────────────────────────────────────────────────────

  Widget _searchField() {
    return TextField(
      controller: _search,
      onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
      textInputAction: TextInputAction.search,
      style: NytoText.body,
      cursorColor: NytoColors.cta,
      decoration: InputDecoration(
        hintText: 'Search $interestCount interests',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _search.clear();
                  setState(() => _query = '');
                },
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        filled: true,
        fillColor: NytoColors.surfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: NytoColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: NytoColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: NytoColors.cta, width: 1.4),
        ),
      ),
    );
  }

  // ── Catalogue ──────────────────────────────────────────────────────────

  Widget _groups() {
    return ListView.builder(
      padding: const EdgeInsets.only(top: NytoSpace.md, bottom: NytoSpace.xl),
      itemCount: interestCatalog.length,
      itemBuilder: (context, g) {
        final group = interestCatalog[g];
        final open = _expanded.contains(group.id);
        final hidden = group.items.length - _preview;
        final shown = open || hidden <= 0
            ? group.items
            : group.items.take(_preview).toList();
        return NytoReveal(
          index: g + 4,
          child: Padding(
            padding: const EdgeInsets.only(bottom: NytoSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Row(
                    children: [
                      Text(group.emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      Text(group.label, style: NytoText.title3),
                    ],
                  ),
                ),
                const SizedBox(height: NytoSpace.sm),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in shown) _chip(item),
                      if (!open && hidden > 0)
                        _moreChip(
                          '+ $hidden more',
                          () => setState(() => _expanded.add(group.id)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _results() {
    final hits = [
      for (final g in interestCatalog)
        for (final i in g.items)
          if (i.label.toLowerCase().contains(_query)) i,
    ];
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: NytoSpace.xl),
        child: Text(
          'Nothing for “$_query” yet. Try a broader word.',
          style: NytoText.callout,
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: NytoSpace.md, bottom: NytoSpace.xl),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final i in hits) _chip(i)],
      ),
    );
  }

  Widget _chip(_Item item) {
    final on = _picked.contains(item.id);
    final full = _picked.length >= _max && !on;
    return Semantics(
      button: true,
      selected: on,
      label: item.label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: on ? 1.04 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: full ? 0.45 : 1,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _toggle(item.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
                decoration: BoxDecoration(
                  color: on ? NytoColors.cta : NytoColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: on ? NytoColors.cta : NytoColors.border,
                  ),
                  boxShadow: on
                      ? [
                          BoxShadow(
                            color: NytoColors.cta.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(item.emoji, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 7),
                    Text(
                      item.label,
                      style: NytoText.callout.copyWith(
                        color: on ? Colors.white : NytoColors.headline,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _moreChip(String label, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: NytoColors.ctaTint,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: NytoText.callout.copyWith(
              color: NytoColors.ctaDeep,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
