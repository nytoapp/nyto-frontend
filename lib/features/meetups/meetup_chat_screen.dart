import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/domain/meetup.dart';
import 'package:nyto_app/features/chat/chat_ui.dart';

/// Meetup group chat. The meetup chat has no realtime channel yet, so the
/// thread refreshes quietly every few seconds while it's open.
class MeetupChatScreen extends StatefulWidget {
  const MeetupChatScreen({super.key, required this.meetup});

  final Meetup meetup;

  @override
  State<MeetupChatScreen> createState() => _MeetupChatScreenState();
}

class _MeetupChatScreenState extends State<MeetupChatScreen>
    with WidgetsBindingObserver {
  static const _pollEvery = Duration(seconds: 8);

  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _thread = ChatThread();

  bool _loading = true;
  bool _polling = false;
  String? _error;
  String? _myUserId;
  Timer? _poll;

  Meetup get _m => widget.meetup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(_pollEvery, (_) => _refresh());
  }

  // ── Data ─────────────────────────────────────────────────────────────────

  Iterable<ChatLine> _parse(List<Map<String, dynamic>> rows,
      {bool live = false}) sync* {
    for (final row in rows) {
      yield ChatLine.fromJson(
        row,
        isMine: (id) => _myUserId != null && id == _myUserId,
        live: live,
      );
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // Who am I — so my messages sit on the right. Optional.
    final me = _myUserId == null ? _whoAmI() : Future.value(_myUserId);

    try {
      final rows = await meetupsApi.messages(_m.id);
      _myUserId ??= await me;
      if (!mounted) return;
      setState(() {
        _thread.replaceAll(_parse(rows));
        _loading = false;
      });
      _startPolling();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Couldn’t load this chat. Check your connection and try '
            'again.';
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (_loading || _polling || _error != null) return;
    _polling = true;
    try {
      final rows = await meetupsApi.messages(_m.id);
      if (!mounted) return;
      var changed = false;
      for (final l in _parse(rows, live: true)) {
        changed = _thread.upsert(l) || changed;
      }
      if (changed) setState(() {});
    } catch (_) {
      // Quiet: the next tick tries again.
    } finally {
      _polling = false;
    }
  }

  Future<void> _relabel() async {
    try {
      final rows = await meetupsApi.messages(_m.id);
      if (mounted) setState(() => _thread.replaceAll(_parse(rows)));
    } catch (_) {}
  }

  Future<String?> _whoAmI() async {
    try {
      final json = await authApi.me();
      final user = json['user'];
      return user is Map ? user['id'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _send([ChatLine? retry]) async {
    final text = retry?.text ?? _controller.text.trim();
    if (text.isEmpty) return;
    final cid = retry?.clientId ?? newClientMessageId('m');

    setState(() {
      if (retry == null) {
        _controller.clear();
        final now = DateTime.now();
        _thread.addPending(
          ChatLine(
            id: cid,
            clientId: cid,
            senderId: _myUserId ?? 'me',
            senderName: 'You',
            text: text,
            createdAt: now,
            isYou: true,
            state: ChatSendState.sending,
            arrivedAt: now,
          ),
        );
      } else {
        _thread.setState(cid, ChatSendState.sending);
      }
    });
    _toLatest();

    try {
      final res = await meetupsApi.sendMessage(
        meetupId: _m.id,
        body: text,
        clientMessageId: cid,
      );
      final message = res['message'];
      if (message is Map) {
        final json = message.cast<String, dynamic>();
        final learnedMe = _myUserId == null;
        _myUserId ??= json['senderId'] as String?;
        if (!mounted) return;
        setState(() {
          _thread.upsert(
            ChatLine.fromJson(json, isMine: (id) => id == _myUserId),
          );
        });
        // Now that we know who "me" is, redraw history on the right side.
        if (learnedMe && _myUserId != null) unawaited(_relabel());
      } else if (mounted) {
        setState(() => _thread.setState(cid, ChatSendState.failed));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _thread.setState(cid, ChatSendState.failed));
      showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _thread.setState(cid, ChatSendState.failed));
      showNytoToast(
        context,
        'Message not sent. Check your connection and tap it to retry.',
        error: true,
      );
    }
  }

  void _toLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || _scroll.offset < 1) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _senderActions(ChatLine l) {
    if (l.senderId.isEmpty) return;
    showChatActions(
      context,
      title: l.senderName,
      subtitle: 'Going to ${_m.title}',
      leading: ChatAvatar(name: l.senderName, seed: l.senderId, size: 44),
      actions: [
        ChatSheetAction(
          icon: Icons.flag_outlined,
          label: 'Report ${l.senderName}',
          detail: 'Goes to the NYTO team, not to them.',
          onTap: () => reportChatUser(
            context,
            userId: l.senderId,
            name: l.senderName,
            where: 'Meetup chat ${_m.id} · ${_m.title}',
          ),
        ),
        ChatSheetAction(
          icon: Icons.block_rounded,
          label: 'Block ${l.senderName}',
          detail: 'They won’t be able to message you privately.',
          destructive: true,
          onTap: () => blockChatUser(
            context,
            userId: l.senderId,
            name: l.senderName,
          ),
        ),
      ],
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  String get _where {
    final w = _m.groupName ?? _m.venueName ?? _m.publicLocation;
    return w.trim();
  }

  @override
  Widget build(BuildContext context) {
    final starts = _m.startsAt.toLocal();
    final ready = !_loading && _error == null;
    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ChatHeader(
              title: _m.title,
              subtitle: [
                ChatTime.event(starts),
                if (_where.isNotEmpty) _where,
              ].join(' · '),
              avatar: ChatGroupAvatar(
                label: _m.title,
                icon: Icons.groups_rounded,
                size: 40,
              ),
            ),
            Expanded(child: _body(starts)),
            if (ready)
              ChatComposer(
                controller: _controller,
                focusNode: _focus,
                hint: 'Message the group',
                onSend: _send,
              ),
            if (!ready)
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }

  Widget _body(DateTime starts) {
    if (_loading) return const ChatThreadSkeleton();
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(NytoSpace.gutter),
        children: [
          NytoErrorBanner(
            title: 'Couldn’t open the meetup chat',
            message: _error!,
            onRetry: _load,
          ),
        ],
      );
    }
    return ChatMessageList(
      controller: _scroll,
      lines: _thread.lines,
      group: true,
      onRetry: (l) => _send(l),
      onSender: _senderActions,
      top: Padding(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.lg,
          NytoSpace.lg,
          NytoSpace.lg,
          NytoSpace.md,
        ),
        child: Column(
          children: [
            ChatGroupAvatar(
              label: _m.title,
              icon: Icons.groups_rounded,
              size: 64,
            ),
            const SizedBox(height: NytoSpace.sm),
            Text(_m.title, textAlign: TextAlign.center, style: NytoText.title3),
            const SizedBox(height: 2),
            Text(ChatTime.event(starts), style: NytoText.footnote),
            const SizedBox(height: NytoSpace.xs),
            Text(
              _thread.isEmpty
                  ? 'Everyone confirmed for this meetup can read and post '
                      'here. Start it off.'
                  : 'Everyone confirmed for this meetup can read and post '
                      'here.',
              textAlign: TextAlign.center,
              style: NytoText.footnote,
            ),
          ],
        ),
      ),
    );
  }
}
