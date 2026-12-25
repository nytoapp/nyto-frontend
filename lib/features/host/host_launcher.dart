import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/spares/post_spare_screen.dart';

/// What the Host button can start.
enum HostOutcome { plan, spare }

/// The Host button's one sheet: every kind of plan, with its photo, and a
/// quieter door for a spare ticket or seat.
abstract final class HostLauncher {
  static const kinds = [
    (DsCategory.sports, 'A game, a run, a match'),
    (DsCategory.movies, 'A show with company'),
    (DsCategory.dining, 'A table to share'),
    (DsCategory.art, 'Paint, sketch, make'),
    (DsCategory.games, 'Catan, cards, quizzes'),
    (DsCategory.music, 'Gigs and jams'),
    (DsCategory.work, 'Founders and builders'),
  ];

  /// Returns what was published, or null when the member backed out.
  static Future<HostOutcome?> open(BuildContext context) async {
    if (!await requireMember(context, face: JoinFace.host) || !context.mounted) return null;
    final pick = await showDsSheet<Object>(
      context,
      title: 'What are you hosting?',
      subtitle: 'Pick one. You set the time, place and who can join.',
      builder: (_) => const _HostSheet(),
    );
    if (pick == null || !context.mounted) return null;
    if (pick is DsCategory) return await HostPlanScreen.open(context, category: pick) == true ? HostOutcome.plan : null;
    return await PostSpareScreen.open(context) == true ? HostOutcome.spare : null;
  }
}

class _HostSheet extends StatelessWidget {
  const _HostSheet();

  static const spare = 'spare';

  @override
  Widget build(BuildContext context) {
    void pick(Object value) {
      HapticFeedback.selectionClick();
      Navigator.of(context).pop(value);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          crossAxisCount: 2,
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [for (final (c, line) in HostLauncher.kinds.take(6)) _KindTile(category: c, line: line, onTap: () => pick(c))],
        ),
        const SizedBox(height: 10),
        // The seventh kind spans the row, so the grid never ends on a gap.
        SizedBox(
          height: 96,
          child: _KindTile(
            category: HostLauncher.kinds.last.$1,
            line: HostLauncher.kinds.last.$2,
            onTap: () => pick(HostLauncher.kinds.last.$1),
          ),
        ),
        const SizedBox(height: 14),
        DsCard(
          onTap: () => pick(spare),
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: DsColors.violetSoft, borderRadius: BorderRadius.circular(DsRadius.sm)),
                child: const Icon(LucideIcons.ticket, size: 19, color: DsColors.violet),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Got a spare ticket or seat?', style: DsText.label),
                    const SizedBox(height: 2),
                    Text('Pass it on to someone nearby', style: DsText.caption),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
            ],
          ),
        ),
      ],
    );
  }
}

/// A photo tile: the category's own picture under a dark fade, its name and
/// one line of what it means.
class _KindTile extends StatelessWidget {
  const _KindTile({required this.category, required this.line, required this.onTap});

  final DsCategory category;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = category.fallbackPhoto.replaceFirst('asset://', 'assets/');
    return Semantics(
      button: true,
      label: 'Host ${category.label}',
      child: NytoPressable(
        onTap: onTap,
        scale: 0.96,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DsRadius.md),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(photo, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x14000000), Color(0xD9000000)],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: category.color, shape: BoxShape.circle),
                  child: Icon(category.icon, size: 14, color: Colors.white),
                ),
              ),
              Positioned(
                left: 12,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(category.label, maxLines: 1, style: DsText.label.c(Colors.white)),
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(const Color(0xCCFFFFFF))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
