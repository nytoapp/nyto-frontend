import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/chat_api.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/realtime/chat_socket.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/chat/chat_ui.dart';
import 'package:nyto_app/features/chat/direct_chat_screen.dart';

class _Member {
  const _Member({
    required this.id,
    required this.name,
    this.isYou = false,
  });

  final String id;
  final String name;
  final bool isYou;
}

/// Table group chat — HTTP history (paged) + Socket.IO live updates,
/// optimistic sends with client ids, icebreakers from the table.
class TableChatScreen extends StatefulWidget {
  const TableChatScreen({
    super.key,
    required this.tableId,
    this.venueName = 'Venue',
    this.dayLabel = '',
    this.timeLabel = '',
  });

  final String tableId;
  final String venueName;
  final String dayLabel;
  final String timeLabel;

  @override
  State<TableChatScreen> createState() => _TableChatScreenState();
}

class _TableChatScreenState extends State<TableChatScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _thread = ChatThread();

  List<_Member> _members = [];
  List<String> _icebreakers = [];
  int _capacity = 6;
  bool _loading = true;
  bool _canSend = true;
  bool _showPrompts = false;
  String _chatState = 'ACTIVE';
  DateTime? _eventEndsAt;
  DateTime? _chatClosesAt;
  String? _error;
  String? _myUserId;
  String? _nextCursor;
  bool _loadingOlder = false;
  ChatLiveLink? _link;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _loadIcebreakers();
  }

  @override
  void dispose() {
    _markSeen();
    _link?.dispose();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── Data ─────────────────────────────────────────────────────────────────

  ChatLine _line(Map<String, dynamic> json, {bool live = false}) =>
      ChatLine.fromJson(
        json,
        isMine: (id) => _myUserId != null && id == _myUserId,
        live: live,
      );

  Iterable<ChatLine> _parse(Object? rows) sync* {
    if (rows is! List) return;
    for (final row in rows) {
      if (row is Map) yield _line(row.cast<String, dynamic>());
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        chatApi.tableConversation(widget.tableId),
        chatApi.messages(widget.tableId),
      ]);
      final conversation = results[0]['conversation'] as Map<String, dynamic>?;
      final chat = conversation?['chat'] as Map?;
      final members = <_Member>[];
      final raw = conversation?['members'];
      if (raw is List) {
        for (var i = 0; i < raw.length; i++) {
          final m = raw[i];
          if (m is! Map) continue;
          final isYou = m['isYou'] == true;
          final id = m['id'] as String? ?? '$i';
          if (isYou) _myUserId = id;
          members.add(
            _Member(
              id: id,
              name: (m['firstName'] as String?)?.trim().isNotEmpty == true
                  ? (m['firstName'] as String).trim()
                  : 'Guest',
              isYou: isYou,
            ),
          );
        }
      }
      // "You" first, then everyone in the order they joined.
      members.sort((a, b) => a.isYou == b.isYou ? 0 : (a.isYou ? -1 : 1));

      final history = results[1];
      if (!mounted) return;
      setState(() {
        _members = members;
        _capacity = conversation?['capacity'] as int? ?? 6;
        _canSend = chat?['canSend'] == true;
        _chatState = chat?['state'] as String? ?? 'ACTIVE';
        _eventEndsAt = ChatTime.parse(chat?['eventEndsAt']);
        _chatClosesAt = ChatTime.parse(chat?['chatClosesAt']);
        _thread.replaceAll(_parse(history['messages']));
        _nextCursor = history['nextCursor'] as String?;
        _loading = false;
      });
      _markSeen();
      if (_link == null) _connect();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _error = 'The chat took too long to load. Check your connection.';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Couldn’t open this chat. Check your connection and try '
            'again.';
        _loading = false;
      });
    }
  }

  /// Icebreakers live on the public table record. Optional: the chat works
  /// without them.
  Future<void> _loadIcebreakers() async {
    try {
      final json = await tablesApi.getById(widget.tableId);
      final table = json['table'];
      final list = table is Map ? table['icebreakers'] : null;
      if (list is! List || !mounted) return;
      setState(() {
        _icebreakers = list
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      });
    } catch (_) {}
  }

  void _connect() {
    final link = ChatLiveLink(
      join: () => ChatSocket.joinTable(widget.tableId),
      leave: () => ChatSocket.leaveTable(widget.tableId),
      onMessage: (message, payload) {
        if (message['tableId'] != widget.tableId) return;
        _merge(_line(message, live: true));
      },
      onResync: _resync,
    );
    _link = link;
    link.start();
    setState(() {});
  }

  /// After a dropped connection: pull the latest page and merge what we
  /// missed.
  Future<void> _resync() async {
    try {
      final hist = await chatApi.messages(widget.tableId);
      if (!mounted) return;
      var changed = false;
      for (final l in _parse(hist['messages'])) {
        changed = _thread.upsert(l) || changed;
      }
      if (changed) setState(() {});
      _markSeen();
    } catch (_) {}
  }

  Future<void> _loadOlder() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingOlder || _loading) return;
    setState(() => _loadingOlder = true);
    try {
      final hist = await chatApi.messages(widget.tableId, cursor: cursor);
      if (!mounted) return;
      setState(() {
        _thread.prepend(_parse(hist['messages']));
        _nextCursor = hist['nextCursor'] as String?;
      });
    } catch (_) {
      // Leave the cursor so scrolling up retries.
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  void _merge(ChatLine line) {
    if (!mounted) return;
    if (_thread.upsert(line)) {
      setState(() {});
      _markSeen();
    }
  }

  void _markSeen() =>
      ChatReadMarks.markSeen('table', widget.tableId, _thread.lastServerAt);

  // ── Sending ──────────────────────────────────────────────────────────────

  Future<void> _send([ChatLine? retry]) async {
    if (!_canSend) return;
    final text = retry?.text ?? _controller.text.trim();
    if (text.isEmpty) return;
    final cid = retry?.clientId ?? newClientMessageId('c');

    setState(() {
      if (retry == null) {
        _controller.clear();
        _showPrompts = false;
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
      final res = await chatApi.sendMessage(
        tableId: widget.tableId,
        body: text,
        clientMessageId: cid,
      );
      final message = res['message'];
      if (message is Map) {
        _merge(_line(message.cast<String, dynamic>()));
      } else if (mounted) {
        setState(() => _thread.setState(cid, ChatSendState.failed));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _thread.setState(cid, ChatSendState.failed);
        if (e.statusCode == 403) {
          _canSend = false;
          _chatState = 'DISABLED';
        }
      });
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

  void _usePrompt(String prompt) {
    _controller.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    setState(() => _showPrompts = false);
    _focus.requestFocus();
  }

  // ── People ───────────────────────────────────────────────────────────────

  bool get _nightOver {
    final ends = _eventEndsAt;
    return ends != null && !DateTime.now().isBefore(ends);
  }

  Future<void> _openDirect(_Member member) async {
    if (!_nightOver) {
      showNytoToast(
        context,
        'Private chats open after the night, if they accept.',
      );
      return;
    }
    try {
      final res = await chatApi.openDirect(member.id);
      final conversation = res['conversation'] as Map<String, dynamic>?;
      final threadId = conversation?['threadId'] as String? ?? '';
      final peer = conversation?['peer'] as Map?;
      if (!mounted || threadId.isEmpty) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DirectChatScreen(
            threadId: threadId,
            peerName: peer?['firstName'] as String? ?? member.name,
            peerUserId: member.id,
            incomingRequest: conversation?['status'] == 'PENDING' &&
                conversation?['initiatedByMe'] != true,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showNytoToast(
          context,
          'Couldn’t open a private chat. Try again.',
          error: true,
        );
      }
    }
  }

  void _memberActions(_Member m) {
    showChatActions(
      context,
      title: m.name,
      subtitle: 'At your table · ${widget.venueName}',
      leading: ChatAvatar(name: m.name, seed: m.id, size: 44),
      actions: [
        ChatSheetAction(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'Message privately',
          detail: _nightOver
              ? 'Sends a request. You can chat once they accept.'
              : 'Opens after the night, if they accept.',
          onTap: () => _openDirect(m),
        ),
        ChatSheetAction(
          icon: Icons.flag_outlined,
          label: 'Report ${m.name}',
          detail: 'Goes to the NYTO team, not to them.',
          onTap: () => reportChatUser(
            context,
            userId: m.id,
            name: m.name,
            where: 'Table chat ${widget.tableId} · ${widget.venueName}',
          ),
        ),
        ChatSheetAction(
          icon: Icons.block_rounded,
          label: 'Block ${m.name}',
          destructive: true,
          onTap: () => blockChatUser(context, userId: m.id, name: m.name),
        ),
      ],
    );
  }

  void _showTable() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => _TableSheet(
        venue: widget.venueName,
        when: _when,
        members: _members,
        capacity: _capacity,
        nightOver: _nightOver,
        onMember: (m) {
          Navigator.pop(ctx);
          _memberActions(m);
        },
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  String get _when => [
        if (widget.dayLabel.isNotEmpty) widget.dayLabel,
        if (widget.timeLabel.isNotEmpty) widget.timeLabel,
      ].join(' · ');

  String _closesLabel(DateTime d) {
    final now = DateTime.now();
    final time = ChatTime.clock(d);
    if (ChatTime.sameDay(d, now)) return time;
    if (ChatTime.sameDay(d, now.add(const Duration(days: 1)))) {
      return '$time tomorrow';
    }
    return '$time on ${NytoFormat.dayDate(d)}';
  }

  String get _subtitle {
    final parts = [
      if (_when.isNotEmpty) _when,
      if (!_loading && _error == null)
        '${_members.length} of $_capacity seated',
    ];
    return parts.isEmpty ? 'Table chat' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_loading && _error == null;
    return Scaffold(
      backgroundColor: NytoColors.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ChatHeader(
              title: widget.venueName,
              subtitle: _subtitle,
              avatar: ChatGroupAvatar(
                label: widget.venueName,
                size: 40,
                muted: _chatState == 'DISABLED',
              ),
              link: _link?.state,
              onTitleTap: ready ? _showTable : null,
              actions: [
                if (ready)
                  NytoIconButton(
                    icon: Icons.people_alt_outlined,
                    tooltip: 'Your table',
                    onPressed: _showTable,
                  ),
              ],
            ),
            if (_link != null) ChatLinkBanner(link: _link!.state),
            Expanded(child: _body()),
            if (ready) _footer(),
            if (!ready)
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const ChatThreadSkeleton();
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(NytoSpace.gutter),
        children: [
          NytoErrorBanner(
            title: 'Couldn’t open your table chat',
            message: _error!,
            onRetry: _bootstrap,
          ),
        ],
      );
    }
    return ChatMessageList(
      controller: _scroll,
      lines: _thread.lines,
      group: true,
      onRetry: (l) => _send(l),
      onSender: (l) {
        for (final m in _members) {
          if (m.id == l.senderId) return _memberActions(m);
        }
        _memberActions(_Member(id: l.senderId, name: l.senderName));
      },
      loadingOlder: _loadingOlder,
      onNearTop: _nextCursor == null ? null : _loadOlder,
      top: _nextCursor == null ? _intro() : null,
    );
  }

  /// Sits above the first message: who's here, what this chat is, prompts.
  Widget _intro() {
    final helper = !_canSend
        ? 'This chat has closed. You can still ask people from your table '
            'for a private chat.'
        : _nightOver
            ? 'The night’s over. Tap someone to ask for a private chat.'
            : 'Just for your table. Private chats open after the night, if '
                'both of you want.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, NytoSpace.xs, 4, NytoSpace.md),
      child: NytoCard(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.md,
          NytoSpace.lg,
          NytoSpace.md,
          NytoSpace.md,
        ),
        child: Column(
          children: [
            ChatGroupAvatar(
              label: widget.venueName,
              size: 60,
              muted: !_canSend,
            ),
            const SizedBox(height: NytoSpace.sm),
            Text(
              widget.venueName,
              textAlign: TextAlign.center,
              style: NytoText.title3,
            ),
            if (_when.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(_when, style: NytoText.footnote),
            ],
            const SizedBox(height: NytoSpace.md),
            _MemberStrip(
              members: _members,
              capacity: _capacity,
              onMember: _memberActions,
            ),
            const SizedBox(height: NytoSpace.sm),
            Text(helper, textAlign: TextAlign.center, style: NytoText.footnote),
            if (_canSend && _icebreakers.isNotEmpty) ...[
              const SizedBox(height: NytoSpace.lg),
              const NytoDivider(),
              const SizedBox(height: NytoSpace.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'CONVERSATION STARTERS',
                  style: NytoText.eyebrow,
                ),
              ),
              const SizedBox(height: NytoSpace.xs),
              for (final p in _icebreakers.take(4))
                Padding(
                  padding: const EdgeInsets.only(top: NytoSpace.xs),
                  child: _PromptTile(text: p, onTap: () => _usePrompt(p)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    if (!_canSend) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: NytoSpace.sm),
          child: ChatNotice(
            icon: Icons.lock_outline_rounded,
            text: 'This table chat has closed. You can still message people '
                'from your table privately.',
            actionLabel: 'Your table',
            onAction: _showTable,
          ),
        ),
      );
    }

    final closes = _chatClosesAt;
    final grace = _chatState == 'GRACE_PERIOD' && closes != null;
    final hasPrompts = _icebreakers.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (grace)
          ChatNotice(
            icon: Icons.schedule_rounded,
            text: 'This chat stays open until ${_closesLabel(closes)}.',
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: _showPrompts && hasPrompts
              ? _PromptRail(prompts: _icebreakers, onPick: _usePrompt)
              : const SizedBox(width: double.infinity),
        ),
        ChatComposer(
          controller: _controller,
          focusNode: _focus,
          hint: 'Message your table',
          onSend: _send,
          leading: hasPrompts
              ? Semantics(
                  button: true,
                  toggled: _showPrompts,
                  label: 'Conversation starters',
                  excludeSemantics: true,
                  child: NytoPressable(
                    onTap: () => setState(() => _showPrompts = !_showPrompts),
                    child: SizedBox(
                      width: 44,
                      height: 46,
                      child: Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 21,
                        color: _showPrompts
                            ? NytoColors.cta
                            : NytoColors.subtext,
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pieces
// ═══════════════════════════════════════════════════════════════════════════

class _MemberStrip extends StatelessWidget {
  const _MemberStrip({
    required this.members,
    required this.capacity,
    required this.onMember,
  });

  final List<_Member> members;
  final int capacity;
  final void Function(_Member) onMember;

  @override
  Widget build(BuildContext context) {
    final open = (capacity - members.length).clamp(0, 12);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: NytoSpace.xs,
      runSpacing: NytoSpace.sm,
      children: [
        for (final m in members)
          Semantics(
            button: !m.isYou,
            label: m.isYou ? 'You' : '${m.name}. Options',
            excludeSemantics: true,
            child: NytoPressable(
              onTap: m.isYou ? null : () => onMember(m),
              child: SizedBox(
                width: 56,
                child: Column(
                  children: [
                    ChatAvatar(name: m.name, seed: m.id, size: 44),
                    const SizedBox(height: 4),
                    Text(
                      m.isYou ? 'You' : m.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NytoText.caption.copyWith(
                        color: m.isYou ? NytoColors.cta : NytoColors.subtext,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (var i = 0; i < open; i++)
          SizedBox(
            width: 56,
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: NytoColors.borderStrong),
                  ),
                ),
                const SizedBox(height: 4),
                Text('Open', style: NytoText.caption),
              ],
            ),
          ),
      ],
    );
  }
}

class _PromptTile extends StatelessWidget {
  const _PromptTile({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Use prompt: $text',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.985,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          decoration: BoxDecoration(
            color: NytoColors.ground,
            borderRadius: BorderRadius.circular(NytoRadius.input),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: NytoText.callout.copyWith(color: NytoColors.headline),
                ),
              ),
              const SizedBox(width: NytoSpace.xs),
              const Icon(
                Icons.north_west_rounded,
                size: 16,
                color: NytoColors.cta,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromptRail extends StatelessWidget {
  const _PromptRail({required this.prompts, required this.onPick});

  final List<String> prompts;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.sm,
          NytoSpace.xs,
          NytoSpace.sm,
          0,
        ),
        itemCount: prompts.length,
        separatorBuilder: (_, __) => const SizedBox(width: NytoSpace.xs),
        itemBuilder: (_, i) {
          final p = prompts[i];
          return Semantics(
            button: true,
            label: 'Use prompt: $p',
            excludeSemantics: true,
            child: NytoPressable(
              onTap: () => onPick(p),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 260),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NytoColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(NytoRadius.pill),
                  border: Border.all(color: NytoColors.border),
                ),
                child: Text(
                  p,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: NytoText.label.copyWith(height: 1.25),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TableSheet extends StatelessWidget {
  const _TableSheet({
    required this.venue,
    required this.when,
    required this.members,
    required this.capacity,
    required this.nightOver,
    required this.onMember,
  });

  final String venue;
  final String when;
  final List<_Member> members;
  final int capacity;
  final bool nightOver;
  final ValueChanged<_Member> onMember;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.gutter,
            0,
            NytoSpace.gutter,
            NytoSpace.md,
          ),
          children: [
            Text('Your table', style: NytoText.title3),
            const SizedBox(height: 2),
            Text(
              [venue, if (when.isNotEmpty) when].join(' · '),
              style: NytoText.footnote,
            ),
            const SizedBox(height: NytoSpace.sm),
            Row(
              children: [
                NytoSeatDots(capacity: capacity, taken: members.length),
                const SizedBox(width: NytoSpace.xs),
                Text(
                  '${members.length} of $capacity seated',
                  style: NytoText.caption,
                ),
              ],
            ),
            const SizedBox(height: NytoSpace.md),
            for (var i = 0; i < members.length; i++) ...[
              if (i > 0) const NytoDivider(indent: 56),
              _MemberRow(
                member: members[i],
                nightOver: nightOver,
                onTap: members[i].isYou ? null : () => onMember(members[i]),
              ),
            ],
            const SizedBox(height: NytoSpace.md),
            Text(
              nightOver
                  ? 'Tap someone to ask for a private chat, report or block.'
                  : 'Private chats open after the night, if both of you '
                      'want. You can report or block anyone, any time.',
              style: NytoText.caption,
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.nightOver,
    required this.onTap,
  });

  final _Member member;
  final bool nightOver;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: member.isYou ? 'You' : '${member.name}. Options',
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.99,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              ChatAvatar(name: member.name, seed: member.id, size: 44),
              const SizedBox(width: NytoSpace.sm),
              Expanded(
                child: Text(
                  member.isYou ? '${member.name} (you)' : member.name,
                  style: NytoText.bodyStrong,
                ),
              ),
              if (!member.isYou)
                const Icon(
                  Icons.more_horiz_rounded,
                  color: NytoColors.muted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
