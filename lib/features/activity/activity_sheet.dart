import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/group_chat_screen.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';
import 'package:nyto_app/features/explore/data/explore_models.dart';
import 'package:nyto_app/features/explore/data/explore_repository.dart';
import 'package:nyto_app/features/explore/plan_detail_screen.dart';
import 'package:nyto_app/features/host/hosted_plan_screen.dart';

String _str(Object? v) => v is String ? v : '';

enum ActivityKind { hello, joined, chat, club }

/// One line in the bell sheet. The server builds these from real events.
@immutable
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    required this.target,
  });

  factory ActivityItem.fromJson(Map<String, dynamic> j) => ActivityItem(
    id: _str(j['id']),
    kind: ActivityKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => ActivityKind.chat),
    title: _str(j['title']),
    body: _str(j['body']),
    at: DateTime.tryParse(_str(j['at']))?.toLocal() ?? DateTime.now(),
    target: j['target'] is Map ? (j['target'] as Map).cast<String, dynamic>() : const {},
  );

  final String id;
  final ActivityKind kind;
  final String title;
  final String body;
  final DateTime at;
  final Map<String, dynamic> target;
}

class ActivityRepository {
  const ActivityRepository(this._api);
  final ApiClient _api;

  Future<List<ActivityItem>> load() async {
    final json = await _api.get('/activity', auth: true).timeout(const Duration(seconds: 12));
    final items = json['items'];
    return items is List ? items.whereType<Map>().map((m) => ActivityItem.fromJson(m.cast())).toList() : const [];
  }
}

final activityRepository = ActivityRepository(apiClient);

/// The Explore bell. [onOpenRequests] takes the member to Chats › Requests.
Future<void> showActivitySheet(BuildContext context, {required VoidCallback onOpenRequests}) {
  return showDsSheet<void>(
    context,
    title: 'Activity',
    builder: (ctx) => _ActivityList(
      onOpen: (item) async {
        Navigator.pop(ctx);
        await _open(context, item, onOpenRequests);
      },
    ),
  );
}

Future<void> _open(BuildContext context, ActivityItem item, VoidCallback onOpenRequests) async {
  final t = item.target;
  final id = _str(t['id']);
  switch (_str(t['type'])) {
    case 'requests':
      onOpenRequests();
    case 'hosted':
      await HostedPlanScreen.open(context, id);
    case 'group':
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(ref: GroupRef(GroupKind.parse(_str(t['kind']).toLowerCase()), id))));
    case 'plan':
      try {
        final detail = await exploreRepository.detail(PlanSource.meetup, id);
        if (context.mounted) await Navigator.of(context).push(PlanDetailScreen.route(detail.card));
      } catch (_) {
        if (context.mounted) showDsToast(context, 'This plan isn’t available any more.', icon: LucideIcons.calendarX);
      }
  }
}

class _ActivityList extends StatefulWidget {
  const _ActivityList({required this.onOpen});

  final ValueChanged<ActivityItem> onOpen;

  @override
  State<_ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends State<_ActivityList> {
  late Future<List<ActivityItem>> _items = activityRepository.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ActivityItem>>(
      future: _items,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            children: List.generate(
              3,
              (_) => const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: DsSkeleton(height: 64, radius: DsRadius.md),
              ),
            ),
          );
        }
        if (snap.hasError) {
          return Column(
            children: [
              Text('Couldn’t load activity.', style: DsText.callout),
              const SizedBox(height: 12),
              DsButton(
                'Try again',
                style: DsButtonStyle.outline,
                size: DsButtonSize.sm,
                onTap: () => setState(() {
                  _items = activityRepository.load();
                }),
              ),
            ],
          );
        }
        final items = snap.data ?? const <ActivityItem>[];
        if (items.isEmpty) return const _CaughtUp();
        return Column(
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DsCard(
                  radius: DsRadius.md,
                  padding: const EdgeInsets.all(12),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onOpen(item);
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _KindIcon(item.kind),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                            const SizedBox(height: 2),
                            Text(item.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: DsText.caption),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(ChatClock.stamp(item.at), style: DsText.micro.c(DsColors.faint)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon(this.kind);

  final ActivityKind kind;

  @override
  Widget build(BuildContext context) {
    final (icon, color, soft) = switch (kind) {
      ActivityKind.hello => (LucideIcons.hand, DsColors.violet, DsColors.violetSoft),
      ActivityKind.joined => (LucideIcons.userPlus, DsColors.emeraldDeep, DsColors.emeraldSoft),
      ActivityKind.chat => (LucideIcons.messageCircle, DsColors.terracotta, DsColors.terracottaSoft),
      ActivityKind.club => (LucideIcons.megaphone, DsColors.cobalt, DsColors.cobaltSoft),
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(DsRadius.sm)),
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(color: DsColors.emeraldSoft, shape: BoxShape.circle),
          child: const Icon(LucideIcons.bellRing, color: DsColors.emeraldDeep),
        ),
        const SizedBox(height: 12),
        Text('You’re all caught up', style: DsText.bodyStrong),
        const SizedBox(height: 4),
        Text(
          'Hellos, people joining your plans, group chats opening and new plans from clubs you follow show up here.',
          textAlign: TextAlign.center,
          style: DsText.callout,
        ),
      ],
    ),
  );
}
