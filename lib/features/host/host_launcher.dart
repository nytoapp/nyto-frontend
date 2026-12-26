import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/core/widgets/nyto_motion.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/gate/join_card.dart';
import 'package:nyto_app/features/host/host_plan_screen.dart';
import 'package:nyto_app/features/spares/data/spare_models.dart';
import 'package:nyto_app/features/spares/post_spare_screen.dart';

/// What the Host button can start.
enum HostOutcome { plan, spare }

/// The Host button's menu. Two clear jobs, like a create menu should be:
/// start a plan (with one-tap shortcuts per kind), or pass on a spare.
abstract final class HostLauncher {
  static const kinds = [
    DsCategory.sports,
    DsCategory.movies,
    DsCategory.dining,
    DsCategory.art,
    DsCategory.games,
    DsCategory.music,
    DsCategory.work,
  ];

  /// Returns what was published, or null when the member backed out.
  static Future<HostOutcome?> open(BuildContext context) async {
    if (!await requireMember(context, face: JoinFace.host) || !context.mounted) return null;
    final pick = await showDsSheet<_Pick>(context, title: 'Host', builder: (_) => const _HostMenu());
    if (pick == null || !context.mounted) return null;
    if (pick.spare case final kind?) return await PostSpareScreen.open(context, kind: kind) == true ? HostOutcome.spare : null;
    return await HostPlanScreen.open(context, category: pick.category) == true ? HostOutcome.plan : null;
  }
}

class _Pick {
  const _Pick.plan([this.category]) : spare = null;
  const _Pick.spare(SpareKind this.spare) : category = null;

  final DsCategory? category;
  final SpareKind? spare;
}

class _HostMenu extends StatelessWidget {
  const _HostMenu();

  @override
  Widget build(BuildContext context) {
    void pick(_Pick p) {
      HapticFeedback.selectionClick();
      Navigator.of(context).pop(p);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Row(
                icon: LucideIcons.sparkles,
                gradient: true,
                title: 'Host a plan',
                line: 'Pick a time and place. People join you.',
                onTap: () => pick(const _Pick.plan()),
              ),
              Divider(height: 1, color: DsColors.border),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  itemCount: HostLauncher.kinds.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final c = HostLauncher.kinds[i];
                    return _Kind(category: c, onTap: () => pick(_Pick.plan(c)));
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('Can’t make it? Pass it on', style: DsText.labelSm.c(DsColors.muted)),
        ),
        DsCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _Row(
                icon: LucideIcons.ticket,
                tone: DsCategory.movies.color,
                title: 'A spare movie ticket',
                line: 'Free, or at the printed price.',
                onTap: () => pick(const _Pick.spare(SpareKind.movie)),
              ),
              Divider(height: 1, indent: 70, color: DsColors.border),
              _Row(
                icon: LucideIcons.trophy,
                tone: DsCategory.sports.color,
                title: 'An open spot in your game',
                line: 'Fill the last places in a match.',
                onTap: () => pick(const _Pick.spare(SpareKind.sports)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.line, required this.onTap, this.tone, this.gradient = false});

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onTap;
  final Color? tone;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final c = tone ?? DsColors.terracotta;
    return Semantics(
      button: true,
      label: '$title. $line',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DsRadius.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: gradient ? DsGradients.brand : null,
                  color: gradient ? null : c.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(DsRadius.sm),
                ),
                child: Icon(icon, size: 20, color: gradient ? Colors.white : c),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: DsText.label),
                    const SizedBox(height: 2),
                    Text(line, maxLines: 2, style: DsText.caption),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: DsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}

/// A one-tap shortcut: opens the composer with this kind already chosen.
class _Kind extends StatelessWidget {
  const _Kind({required this.category, required this.onTap});

  final DsCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Host ${category.label}',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.92,
        child: SizedBox(
          width: 62,
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: category.soft, shape: BoxShape.circle),
                child: Icon(category.icon, size: 20, color: category.color),
              ),
              const SizedBox(height: 6),
              Text(
                _short(category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: DsText.micro.c(DsColors.ink2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _short(DsCategory c) => switch (c) {
    DsCategory.games => 'Games',
    DsCategory.music => 'Music',
    DsCategory.work => 'Work',
    _ => c.label,
  };
}
