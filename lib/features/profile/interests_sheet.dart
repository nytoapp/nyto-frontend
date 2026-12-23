import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/onboarding/interest_catalog.dart';

/// Edit the interests that drive "For your vibe" on Explore.
///
/// Returns the saved list, or null when the user closes without saving.
/// Unknown ids already on the profile (custom picks, retired items) are kept
/// so editing here never silently deletes something the user chose.
abstract final class InterestsSheet {
  /// Server accepts up to 20; signup caps at 8 so the first pick stays focused.
  static const maxPicks = 20;
  static const minPicks = 1;

  static Future<List<String>?> show(BuildContext context, {required List<String> current}) {
    return showDsSheet<List<String>>(
      context,
      title: 'Your interests',
      subtitle: 'We use these to pick plans “For your vibe” on Explore.',
      scrollable: false,
      builder: (_) => _Body(initial: current),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({required this.initial});

  final List<String> initial;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  static final _known = {
    for (final g in interestCatalog)
      for (final i in g.items) i.id,
  };

  // Insertion-ordered: the first picks weigh most in recommendations.
  late final Set<String> _picked = {...widget.initial};
  bool _saving = false;

  int get _count => _picked.where(_known.contains).length;

  bool get _changed {
    final before = widget.initial.toSet();
    return before.length != _picked.length || !before.containsAll(_picked);
  }

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_picked.remove(id)) return;
      if (_picked.length >= InterestsSheet.maxPicks) {
        showDsToast(context, 'Up to ${InterestsSheet.maxPicks} interests', icon: LucideIcons.info);
        return;
      }
      _picked.add(id);
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final list = _picked.toList(growable: false);
      await authApi.updateMe({'interests': list});
      if (mounted) Navigator.of(context).pop(list);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDsToast(context, 'Couldn’t save. Check your connection and try again.', icon: LucideIcons.wifiOff);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _changed && _count >= InterestsSheet.minPicks && !_saving;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final group in interestCatalog) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 10),
                    child: Text('${group.emoji}  ${group.label.toUpperCase()}', style: DsText.eyebrow.c(DsColors.muted)),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in group.items)
                        _Chip(label: '${item.emoji} ${item.label}', selected: _picked.contains(item.id), onTap: () => _toggle(item.id)),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _count == 0 ? 'Pick at least one' : '$_count picked',
          textAlign: TextAlign.center,
          style: DsText.caption.c(_count == 0 ? DsColors.terracotta : DsColors.muted),
        ),
        const SizedBox(height: 10),
        DsButton('Save interests', expand: true, loading: _saving, onTap: canSave ? _save : null),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? DsColors.ink : DsColors.card,
            borderRadius: BorderRadius.circular(DsRadius.pill),
            border: Border.all(color: selected ? DsColors.ink : DsColors.border),
          ),
          child: Text(label, style: DsText.labelSm.c(selected ? DsColors.onInk : DsColors.ink)),
        ),
      ),
    );
  }
}
