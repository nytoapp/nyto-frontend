import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chat/chat_ui.dart' show ChatLiveLink, reportChatUser;
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/chats_repository.dart';
import 'package:nyto_app/features/chats/group_chat_screen.dart';
import 'package:nyto_app/features/chats/private_chat_screen.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';

/// Chats tab: Groups (every plan you're on), Private (people you've
/// connected with, and hellos you sent) and Requests (hellos waiting on you).
class ChatsTab extends StatefulWidget {
  const ChatsTab({super.key, this.active = false, this.onExplore, this.openRequests});

  /// The shell keeps this tab alive; it refreshes whenever it is shown.
  final bool active;

  /// Empty Groups lane: take the member to Explore.
  final VoidCallback? onExplore;

  /// Bumped by the shell to jump straight to the Requests lane.
  final Listenable? openRequests;

  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

enum _Lane { groups, private, requests }

class _ChatsTabState extends State<ChatsTab> with WidgetsBindingObserver {
  final _repo = chatsRepository;

  _Lane _lane = _Lane.groups;

  void _showRequests() {
    if (mounted) setState(() => _lane = _Lane.requests);
  }

  bool _loading = true;
  String? _error;
  List<GroupSummary> _groups = const [];
  List<PrivateThread> _private = const [];
  List<PrivateThread> _requests = const [];
  final Set<String> _busy = {};

  ChatLiveLink? _link;
  Timer? _poll;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    widget.openRequests?.addListener(_showRequests);
    WidgetsBinding.instance.addObserver(this);
    _load();
    _link = ChatLiveLink(
      join: () {},
      leave: () {},
      onMessage: (_, __) => _refreshSoon(),
      onResync: () => _load(silent: true),
      extraEvents: {'direct.updated': (_) => _refreshSoon()},
    )..start();
    _syncPolling();
  }

  @override
  void didUpdateWidget(covariant ChatsTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load(silent: true);
    _syncPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) _load(silent: true);
    _syncPolling();
  }

  @override
  void dispose() {
    widget.openRequests?.removeListener(_showRequests);
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _debounce?.cancel();
    _link?.dispose();
    super.dispose();
  }

  /// Group badges move without a socket room per chat: a light refresh every
  /// 20 seconds while the tab is on screen, never in the background.
  void _syncPolling() {
    final visible = widget.active && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (visible && _poll == null) {
      _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load(silent: true));
    } else if (!visible) {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _refreshSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait<Object>([_repo.groups(), _repo.threads(requests: false), _repo.threads(requests: true)]);
      final groups = results[0] as List<GroupSummary>;
      final private = results[1] as List<PrivateThread>;
      final requests = results[2] as List<PrivateThread>;
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _private = private;
        _requests = requests;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // A failed quiet refresh keeps what is on screen.
        if (!silent || _groups.isEmpty) _error = _describe(e);
      });
    }
  }

  static String _describe(Object e) => switch (e) {
    ApiException(:final message) => message,
    TimeoutException() => 'The connection is slow. Pull down to try again.',
    _ => 'Couldn’t reach NYTO. Pull down to try again.',
  };

  // ── Navigation ────────────────────────────────────────────────────────

  Future<void> _openGroup(GroupSummary g) async {
    HapticFeedback.selectionClick();
    setState(() => _groups = [for (final x in _groups) x.ref == g.ref ? x.read() : x]);
    await GroupChatScreen.open(context, g);
    if (mounted) _load(silent: true);
  }

  Future<void> _openThread(PrivateThread t) async {
    HapticFeedback.selectionClick();
    await PrivateChatScreen.open(context, t);
    if (mounted) _load(silent: true);
  }

  // ── Requests ──────────────────────────────────────────────────────────

  Future<void> _accept(PrivateThread t) async {
    setState(() => _busy.add(t.id));
    try {
      await _repo.accept(t.id);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      setState(() => _requests = _requests.where((r) => r.id != t.id).toList());
      await _openThread(t.accepted());
    } catch (e) {
      if (mounted) showDsToast(context, _describe(e), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy.remove(t.id));
    }
  }

  Future<void> _ignore(PrivateThread t) async {
    setState(() => _busy.add(t.id));
    try {
      await _repo.ignore(t.id);
      if (!mounted) return;
      setState(() => _requests = _requests.where((r) => r.id != t.id).toList());
      showDsToast(context, 'Ignored. ${t.peerName} won’t be told.', icon: LucideIcons.eyeOff);
    } catch (e) {
      if (mounted) showDsToast(context, _describe(e), icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _busy.remove(t.id));
    }
  }

  Future<void> _safety(PrivateThread t) async {
    final choice = await showDsSheet<String>(
      context,
      title: t.peerName,
      subtitle: 'They won’t be told about either of these.',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton('Block ${t.peerName}', icon: LucideIcons.ban, style: DsButtonStyle.danger, onTap: () => Navigator.pop(ctx, 'block')),
          const SizedBox(height: 10),
          DsButton('Report', icon: LucideIcons.flag, style: DsButtonStyle.outline, onTap: () => Navigator.pop(ctx, 'report')),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') {
      await reportChatUser(context, userId: t.peerId, name: t.peerName, where: 'Say hi request');
      return;
    }
    try {
      await _repo.block(t.peerId);
      if (!mounted) return;
      setState(() => _requests = _requests.where((r) => r.id != t.id).toList());
      showDsToast(context, '${t.peerName} is blocked', icon: LucideIcons.ban);
    } catch (e) {
      if (mounted) showDsToast(context, _describe(e), icon: LucideIcons.circleAlert);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final privateUnread = _private.fold<int>(0, (n, t) => n + t.unreadCount);
    return ColoredBox(
      color: DsColors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: const BoxDecoration(
              color: DsColors.canvas,
              border: Border(bottom: BorderSide(color: DsColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: Text('Chats', style: DsText.title1)),
                const SizedBox(height: 12),
                DsSegmented(
                  items: const ['Groups', 'Private', 'Requests'],
                  index: _lane.index,
                  badges: {if (privateUnread > 0) 1: privateUnread, if (_requests.isNotEmpty) 2: _requests.length},
                  onChanged: (i) => setState(() => _lane = _Lane.values[i]),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: DsColors.terracotta,
              onRefresh: _load,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(key: ValueKey(_lane), child: _laneBody()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _laneBody() {
    if (_loading && _groups.isEmpty && _private.isEmpty && _requests.isEmpty) {
      return const _Skeleton();
    }
    final err = _error;
    if (err != null) {
      return _scroll([
        ChatsEmpty(
          icon: LucideIcons.wifiOff,
          title: 'Chats didn’t load',
          body: err,
          action: DsButton('Try again', size: DsButtonSize.md, onTap: _load),
        ),
      ]);
    }
    return switch (_lane) {
      _Lane.groups =>
        _groups.isEmpty
            ? _scroll([
                ChatsEmpty(
                  icon: LucideIcons.messagesSquare,
                  title: 'No group chats yet',
                  body: 'Book a plan and its group chat opens here, so you can meet everyone before you go.',
                  action: widget.onExplore == null
                      ? null
                      : DsButton('Find a plan', style: DsButtonStyle.brand, size: DsButtonSize.md, onTap: widget.onExplore),
                ),
              ])
            : _scroll([
                for (final g in _groups)
                  if (g.window.canSend) _GroupRow(group: g, onTap: () => _openGroup(g)),
                if (_groups.any((g) => !g.window.canSend)) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                    child: Text('CLOSED', style: DsText.eyebrow.copyWith(fontSize: 11, color: DsColors.faint)),
                  ),
                  for (final g in _groups)
                    if (!g.window.canSend) _GroupRow(group: g, onTap: () => _openGroup(g)),
                ],
              ]),
      _Lane.private =>
        _private.isEmpty
            ? _scroll(const [
                ChatsEmpty(
                  icon: LucideIcons.messageCircleHeart,
                  title: 'No private chats yet',
                  body: 'Open a group chat and tap “Who’s going”. Say hi to someone, and if they say hi back you can chat here.',
                ),
              ])
            : _scroll([for (final t in _private) _PrivateRow(thread: t, onTap: () => _openThread(t))]),
      _Lane.requests =>
        _requests.isEmpty
            ? _scroll(const [
                ChatsEmpty(
                  icon: LucideIcons.hand,
                  title: 'No hellos waiting',
                  body: 'When someone on your plan says hi, it shows up here. Nothing reaches you until you accept.',
                ),
              ])
            : _scroll([
                for (final t in _requests)
                  _RequestCard(
                    thread: t,
                    busy: _busy.contains(t.id),
                    onAccept: () => _accept(t),
                    onIgnore: () => _ignore(t),
                    onMore: () => _safety(t),
                  ),
              ]),
    };
  }

  Widget _scroll(List<Widget> children) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
    itemCount: children.length,
    separatorBuilder: (_, __) => const SizedBox(height: 10),
    itemBuilder: (_, i) => children[i],
  );
}

// ── Rows ───────────────────────────────────────────────────────────────────

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, required this.onTap});
  final GroupSummary group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final closed = !g.window.canSend;
    final last = g.lastMessage;
    final unread = g.unreadCount > 0;
    final preview = last != null
        ? last.preview
        : closed
        ? 'No messages'
        : g.memberCount <= 1
        // Nobody else yet: "say hi to everyone" would be talking to an empty room.
        ? 'You’re the first here. Share the plan to fill it.'
        : 'Group chat is open. Say hi to everyone!';
    final ended = g.window.state == ChatWindowState.grace;
    final closedLabel = g.window.cancelled ? 'Plan cancelled' : 'Chat closed';

    return Opacity(
      opacity: closed ? 0.72 : 1,
      child: DsCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 56, height: 56, child: DsPhoto(g.coverImageUrl, category: g.category)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                      ),
                      const SizedBox(width: 8),
                      if (unread)
                        UnreadBadge(g.unreadCount)
                      else if (last != null)
                        Text(
                          ChatClock.stamp(last.at),
                          style: DsText.micro.copyWith(color: DsColors.faint, fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsText.caption.copyWith(
                      color: unread ? DsColors.ink : DsColors.muted,
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        closed ? LucideIcons.lock : (ended ? LucideIcons.calendarCheck : LucideIcons.calendar),
                        size: 12,
                        color: closed ? DsColors.faint : (ended ? DsColors.muted : DsColors.emeraldDeep),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          closed
                              ? '$closedLabel · ${ChatClock.plan(g.startsAt)}'
                              : ended
                              ? 'Ended · ${ChatClock.plan(g.startsAt)} · chat open a little longer'
                              : '${ChatClock.plan(g.startsAt)} · ${g.memberCount} going',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.micro.c(closed ? DsColors.faint : (ended ? DsColors.muted : DsColors.emeraldDeep)),
                        ),
                      ),
                    ],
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

class _PrivateRow extends StatelessWidget {
  const _PrivateRow({required this.thread, required this.onTap});
  final PrivateThread thread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = thread;
    final last = t.lastMessage;
    final waiting = t.awaitingThem;
    final unread = t.unreadCount > 0;
    final preview = waiting
        ? 'Hi sent · ${t.peerName} can accept when they’re ready'
        : last == null
        ? 'Say something'
        : (last.mine ? 'You: ${last.body}' : last.body);

    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          PersonAvatar(initial: t.peerInitial, seed: t.peerId, size: 46, vivid: !waiting),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(t.peerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.label),
                    ),
                    if (unread)
                      UnreadBadge(t.unreadCount)
                    else if (last != null)
                      Text(
                        ChatClock.stamp(last.at),
                        style: DsText.micro.copyWith(color: DsColors.faint, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DsText.caption.copyWith(
                    color: waiting ? DsColors.violet : (unread ? DsColors.ink : DsColors.ink2),
                    fontWeight: unread || waiting ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (t.originTitle != null) ...[
                  const SizedBox(height: 4),
                  Text('Met on ${t.originTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(DsColors.faint)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.thread, required this.busy, required this.onAccept, required this.onIgnore, required this.onMore});

  final PrivateThread thread;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onIgnore;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final t = thread;
    final note = t.lastMessage?.body;
    return DsCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(initial: t.peerInitial, seed: t.peerId, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${t.peerName} said hi', style: DsText.label),
                    const SizedBox(height: 2),
                    Text(
                      t.originTitle != null ? 'From ${t.originTitle}' : 'From a plan you’re both on',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.micro.c(DsColors.muted),
                    ),
                  ],
                ),
              ),
              DsIconButton(LucideIcons.ellipsis, filled: false, size: 36, tooltip: 'Block or report', onTap: onMore),
            ],
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: DsColors.canvas, borderRadius: BorderRadius.circular(14)),
              child: Text('“$note”', style: DsText.body.copyWith(color: DsColors.ink, fontSize: 15)),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: DsButton('Accept & reply', size: DsButtonSize.md, loading: busy, onTap: busy ? null : onAccept),
              ),
              const SizedBox(width: 10),
              DsButton('Ignore', style: DsButtonStyle.soft, size: DsButtonSize.md, onTap: busy ? null : onIgnore),
            ],
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(16),
    itemCount: 5,
    separatorBuilder: (_, __) => const SizedBox(height: 10),
    itemBuilder: (_, __) => const DsCard(
      padding: EdgeInsets.all(12),
      child: Row(
        children: [
          DsSkeleton(width: 56, height: 56, radius: 16),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DsSkeleton(width: 160, height: 14),
                SizedBox(height: 8),
                DsSkeleton(height: 12),
                SizedBox(height: 8),
                DsSkeleton(width: 120, height: 10),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
