import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/chat_api.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/chat/chat_ui.dart';
import 'package:nyto_app/features/chat/direct_chat_screen.dart';
import 'package:nyto_app/features/home/home_screen.dart' show kNytoNavClearance;
import 'package:nyto_app/features/meetups/meetup_chat_screen.dart';
import 'package:nyto_app/features/table/table_chat_screen.dart';

/// Chats tab — Groups (table + meetup chats) · Private (DMs) · Requests.
///
/// Embedded in Home's IndexedStack: Home paints the linen ground, this tab
/// paints content only and leaves room for the floating nav.
class ChatListTab extends StatefulWidget {
  const ChatListTab({super.key, this.active = false});

  /// IndexedStack keeps this widget alive — refresh when the tab is shown.
  final bool active;

  @override
  State<ChatListTab> createState() => _ChatListTabState();
}

class _GroupEntry {
  const _GroupEntry({
    required this.key,
    required this.title,
    required this.preview,
    required this.meta,
    required this.sortAt,
    required this.ended,
    required this.unread,
    required this.icon,
    required this.open,
    this.lastAt,
  });

  final String key;
  final String title;
  final String preview;
  final String meta;
  final DateTime sortAt;
  final DateTime? lastAt;
  final bool ended;
  final bool unread;
  final IconData icon;
  final Widget Function() open;
}

class _ChatListTabState extends State<ChatListTab> {
  int _lane = 0;
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;

  List<Map<String, dynamic>> _tables = [];
  List<MeetupRegistrationRow> _meetups = [];
  List<Map<String, dynamic>> _private = [];
  List<Map<String, dynamic>> _requests = [];

  ChatLiveLink? _link;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _startLive();
  }

  @override
  void didUpdateWidget(covariant ChatListTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load(silent: _loadedOnce);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _link?.dispose();
    super.dispose();
  }

  /// Incoming DM requests and replies arrive on the user room as
  /// `direct.updated` — refresh quietly when one lands.
  void _startLive() {
    final link = ChatLiveLink(
      join: () {},
      leave: () {},
      onMessage: (_, __) {},
      onResync: () => _load(silent: true),
      extraEvents: {
        'direct.updated': (_) {
          _debounce?.cancel();
          _debounce = Timer(
            const Duration(milliseconds: 400),
            () => _load(silent: true),
          );
        },
      },
    );
    _link = link;
    link.start();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    await ChatReadMarks.warm();

    Future<List<MeetupRegistrationRow>> meetups() async {
      try {
        final rows = await meetupsApi.listMyRegistrations();
        return rows
            .map(MeetupRegistrationRow.fromJson)
            .where((r) => r.registration.isConfirmed)
            .toList();
      } catch (_) {
        // Meetups are optional here — table and private chats still load.
        return const [];
      }
    }

    try {
      final results = await Future.wait<Object>([
        chatApi.conversations(),
        chatApi.directConversations('individual'),
        chatApi.directConversations('requests'),
        meetups(),
      ]);
      if (!mounted) return;
      setState(() {
        _tables = results[0] as List<Map<String, dynamic>>;
        _private = results[1] as List<Map<String, dynamic>>;
        _requests = results[2] as List<Map<String, dynamic>>;
        _meetups = results[3] as List<MeetupRegistrationRow>;
        _loading = false;
        _loadedOnce = true;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _error = 'The server took too long to answer. Check your connection '
            'and try again.';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Couldn’t reach NYTO. Check your connection and try again.';
        _loading = false;
      });
    }
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) _load(silent: true);
  }

  // ── Data shaping ─────────────────────────────────────────────────────────

  List<_GroupEntry> get _groups {
    final out = <_GroupEntry>[];

    for (final c in _tables) {
      final tableId = c['tableId'] as String? ?? '';
      if (tableId.isEmpty) continue;
      final venue = c['venueName'] as String? ?? 'Your table';
      final startsAt = ChatTime.parse(c['startsAt']);
      final members = c['memberCount'] as int? ?? 0;
      final capacity = c['capacity'] as int? ?? 6;
      final chat = c['chat'] as Map?;
      final ended = (chat?['state'] as String?) == 'DISABLED';
      final last = c['lastMessage'] as Map?;
      final lastAt = ChatTime.parse(last?['createdAt']);
      final body = (last?['body'] as String? ?? '').trim();
      final sender = (last?['senderName'] as String? ?? '').trim();

      final preview = body.isNotEmpty
          ? (sender.isNotEmpty ? '$sender: $body' : body)
          : ended
              ? 'Chat closed'
              : 'No messages yet. Say hi to your table.';

      out.add(
        _GroupEntry(
          key: 'table_$tableId',
          title: venue,
          preview: preview,
          meta: [
            if (startsAt != null) ChatTime.event(startsAt),
            '$members of $capacity seated',
          ].join(' · '),
          sortAt: lastAt ?? startsAt ?? DateTime(2000),
          lastAt: lastAt,
          ended: ended,
          unread: !ended && ChatReadMarks.isUnread('table', tableId, lastAt),
          icon: Icons.restaurant_rounded,
          open: () => TableChatScreen(
            tableId: tableId,
            venueName: venue,
            dayLabel: startsAt == null ? '' : NytoFormat.dayDate(startsAt),
            timeLabel: startsAt == null ? '' : ChatTime.clock(startsAt),
          ),
        ),
      );
    }

    for (final row in _meetups) {
      final m = row.meetup;
      final starts = m.startsAt.toLocal();
      final ended = m.status == 'CANCELLED' || m.status == 'COMPLETED';
      final where = m.groupName ?? m.venueName ?? m.publicLocation;
      out.add(
        _GroupEntry(
          key: 'meetup_${m.id}',
          title: m.title,
          preview: m.status == 'CANCELLED'
              ? 'This meetup was cancelled'
              : 'Group chat for everyone going',
          meta: [
            ChatTime.event(starts),
            if (where.trim().isNotEmpty) where.trim(),
          ].join(' · '),
          sortAt: starts,
          ended: ended,
          unread: false,
          icon: Icons.groups_rounded,
          open: () => MeetupChatScreen(meetup: m),
        ),
      );
    }

    out.sort((a, b) {
      if (a.ended != b.ended) return a.ended ? 1 : -1;
      return b.sortAt.compareTo(a.sortAt);
    });
    return out;
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.gutter,
            NytoSpace.md,
            NytoSpace.gutter,
            0,
          ),
          child: Semantics(
            header: true,
            child: Text('Chats', style: NytoText.display),
          ),
        ),
        const SizedBox(height: NytoSpace.lg),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: NytoSpace.gutter),
          child: NytoSegmented(
            index: _lane,
            onChanged: (i) => setState(() => _lane = i),
            segments: [
              const NytoSegment('Groups'),
              const NytoSegment('Private'),
              NytoSegment('Requests', count: _requests.length),
            ],
          ),
        ),
        const SizedBox(height: NytoSpace.xs),
        Expanded(
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: reduce ? 0 : 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, anim) =>
                FadeTransition(opacity: anim, child: child),
            child: KeyedSubtree(
              key: ValueKey('lane_${_lane}_${_loading ? 'l' : 'r'}'),
              child: _lanePane(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _lanePane() {
    if (_loading && !_loadedOnce) return const _ListSkeleton();

    final children = <Widget>[];
    if (_error != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.gutter,
            NytoSpace.sm,
            NytoSpace.gutter,
            NytoSpace.xs,
          ),
          child: NytoErrorBanner(
            title: 'Couldn’t load your chats',
            message: _error!,
            onRetry: _load,
          ),
        ),
      );
      if (!_loadedOnce) return _scrollable(children);
    }

    switch (_lane) {
      case 0:
        final groups = _groups;
        if (groups.isEmpty) {
          return _scrollable(children, empty: const _LaneEmpty.groups());
        }
        var shownEarlier = false;
        var i = 0;
        for (final g in groups) {
          if (g.ended && !shownEarlier) {
            shownEarlier = true;
            children.add(const _LaneLabel('Earlier'));
          } else if (i > 0) {
            children.add(const _RowDivider());
          }
          children.add(
            NytoReveal(
              index: i++,
              child: _ChatRow(
                leading: ChatGroupAvatar(
                  label: g.title,
                  icon: g.icon,
                  muted: g.ended,
                ),
                title: g.title,
                preview: g.preview,
                meta: g.meta,
                stamp: g.lastAt == null ? null : ChatTime.listStamp(g.lastAt!),
                unread: g.unread,
                tag: g.ended ? const NytoTag('Closed', dense: true) : null,
                onTap: () => _push(g.open()),
              ),
            ),
          );
        }
        return _scrollable(children);
      case 1:
        if (_private.isEmpty) {
          return _scrollable(children, empty: const _LaneEmpty.private());
        }
        children.addAll(_directRows(_private, incoming: false));
        return _scrollable(children);
      default:
        if (_requests.isEmpty) {
          return _scrollable(children, empty: const _LaneEmpty.requests());
        }
        children
          ..add(
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NytoSpace.gutter,
                NytoSpace.sm,
                NytoSpace.gutter,
                NytoSpace.xxs,
              ),
              child: Text(
                'People from your tables who’d like to keep talking. Open '
                'one to accept or decline.',
                style: NytoText.footnote,
              ),
            ),
          )
          ..addAll(_directRows(_requests, incoming: true));
        return _scrollable(children);
    }
  }

  List<Widget> _directRows(
    List<Map<String, dynamic>> rows, {
    required bool incoming,
  }) {
    final out = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final c = rows[i];
      final peer = c['peer'] as Map?;
      final name = (peer?['firstName'] as String? ?? '').trim();
      final display = name.isEmpty ? 'Guest' : name;
      final peerId = peer?['id'] as String? ?? '';
      final threadId = c['threadId'] as String? ?? '';
      final status = c['status'] as String? ?? 'PENDING';
      final last = c['lastMessage'] as Map?;
      final lastAt = ChatTime.parse(last?['createdAt']) ??
          ChatTime.parse(c['updatedAt']);
      final body = (last?['body'] as String? ?? '').trim();
      final fromPeer = (last?['senderName'] as String?) == display;
      final outgoingPending = !incoming && status == 'PENDING';

      final preview = body.isEmpty
          ? 'No messages yet'
          : (!incoming && !fromPeer ? 'You: $body' : body);

      if (i > 0) out.add(const _RowDivider());
      out.add(
        NytoReveal(
          index: i,
          child: _ChatRow(
            leading: ChatAvatar(name: display, seed: peerId, size: 52),
            title: display,
            preview: preview,
            meta: outgoingPending ? 'Waiting for $display to accept' : null,
            stamp: lastAt == null ? null : ChatTime.listStamp(lastAt),
            unread: incoming ||
                (!outgoingPending &&
                    ChatReadMarks.isUnread('dm', threadId, lastAt)),
            tag: incoming
                ? const NytoTag('Request', tone: NytoTagTone.accent, dense: true)
                : outgoingPending
                    ? const NytoTag(
                        'Sent',
                        tone: NytoTagTone.outline,
                        dense: true,
                      )
                    : null,
            onTap: threadId.isEmpty || peerId.isEmpty
                ? null
                : () => _push(
                      DirectChatScreen(
                        threadId: threadId,
                        peerName: display,
                        peerUserId: peerId,
                        incomingRequest: incoming,
                      ),
                    ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _scrollable(List<Widget> children, {Widget? empty}) {
    return RefreshIndicator(
      color: NytoColors.cta,
      backgroundColor: NytoColors.surfaceElevated,
      onRefresh: () => _load(silent: true),
      child: empty == null
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(
                top: NytoSpace.xxs,
                bottom: kNytoNavClearance,
              ),
              children: children,
            )
          : CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverList.list(children: children),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: kNytoNavClearance),
                    child: Center(child: NytoReveal(child: empty)),
                  ),
                ),
              ],
            ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.leading,
    required this.title,
    required this.preview,
    required this.onTap,
    this.meta,
    this.stamp,
    this.unread = false,
    this.tag,
  });

  final Widget leading;
  final String title;
  final String preview;
  final String? meta;
  final String? stamp;
  final bool unread;
  final Widget? tag;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = [
      title,
      if (unread) 'New',
      preview,
      if (meta != null) meta!,
      if (stamp != null) stamp!,
    ].join('. ');

    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.985,
        child: Container(
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(
            horizontal: NytoSpace.gutter,
            vertical: NytoSpace.sm,
          ),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.headline.copyWith(
                              fontSize: 16,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (stamp != null) ...[
                          const SizedBox(width: NytoSpace.xs),
                          Text(
                            stamp!,
                            style: NytoText.caption.copyWith(
                              color: unread ? NytoColors.cta : NytoColors.muted,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NytoText.callout.copyWith(
                              color: unread
                                  ? NytoColors.headline
                                  : NytoColors.subtext,
                              fontWeight:
                                  unread ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (tag != null) ...[
                          const SizedBox(width: NytoSpace.xs),
                          tag!,
                        ],
                        if (unread && tag == null) ...[
                          const SizedBox(width: NytoSpace.xs),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: NytoColors.cta,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (meta != null && meta!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NytoText.caption,
                      ),
                    ],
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

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(right: NytoSpace.gutter),
      child: NytoDivider(indent: NytoSpace.gutter + 52 + 14),
    );
  }
}

class _LaneLabel extends StatelessWidget {
  const _LaneLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.lg,
        NytoSpace.gutter,
        NytoSpace.xxs,
      ),
      child: Semantics(
        header: true,
        child: Text(text.toUpperCase(), style: NytoText.eyebrow),
      ),
    );
  }
}

class _LaneEmpty extends StatelessWidget {
  const _LaneEmpty.groups()
      : icon = Icons.forum_outlined,
        title = 'No group chats yet',
        message = 'Your table chat opens at the reveal, 24 hours before your '
            'night. Meetup chats open once your spot is confirmed.';

  const _LaneEmpty.private()
      : icon = Icons.chat_bubble_outline_rounded,
        title = 'No private chats yet',
        message = 'After your night, tap someone in your table chat to send a '
            'request. Once they accept, you can talk here.';

  const _LaneEmpty.requests()
      : icon = Icons.mark_chat_unread_outlined,
        title = 'No requests',
        message = 'When someone from your table wants to keep talking, their '
            'request lands here. You decide whether to reply.';

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return NytoEmptyState(icon: icon, title: title, message: message);
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading chats',
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: NytoSpace.xxs),
        itemCount: 5,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NytoSpace.gutter,
            vertical: NytoSpace.sm,
          ),
          child: Row(
            children: [
              const NytoSkeleton(width: 52, height: 52, radius: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        NytoSkeleton(width: 120.0 + (i % 3) * 30, height: 15),
                        const Spacer(),
                        const NytoSkeleton(width: 44, height: 11),
                      ],
                    ),
                    const SizedBox(height: 9),
                    NytoSkeleton(width: 190.0 - (i % 2) * 40, height: 12),
                    const SizedBox(height: 7),
                    const NytoSkeleton(width: 130, height: 10),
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
