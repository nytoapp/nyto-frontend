import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/chat_api.dart';
import 'package:nyto_app/core/realtime/chat_socket.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:nyto_app/features/chat/chat_ui.dart';

/// 1-to-1 chat: message requests (accept / decline), live updates,
/// optimistic sends with client ids, report and block.
class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.threadId,
    required this.peerName,
    required this.peerUserId,
    this.incomingRequest = false,
  });

  final String threadId;
  final String peerName;
  final String peerUserId;
  final bool incomingRequest;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _thread = ChatThread();

  bool _loading = true;
  bool _incoming = false;
  bool _accepting = false;
  bool _declining = false;
  String? _error;
  String _status = 'PENDING';
  String? _nextCursor;
  bool _loadingOlder = false;
  ChatLiveLink? _link;

  String get _name =>
      widget.peerName.trim().isEmpty ? 'Guest' : widget.peerName.trim();

  @override
  void initState() {
    super.initState();
    _incoming = widget.incomingRequest;
    _bootstrap();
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
        isMine: (id) => id != widget.peerUserId,
        live: live,
      );

  Iterable<ChatLine> _parse(Object? rows) sync* {
    if (rows is! List) return;
    for (final row in rows) {
      if (row is Map) yield _line(row.cast<String, dynamic>());
    }
  }

  void _applyMeta(Map<String, dynamic>? conversation) {
    _status = conversation?['status'] as String? ?? 'PENDING';
    _incoming =
        _status == 'PENDING' && conversation?['initiatedByMe'] != true;
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        chatApi.directThread(widget.threadId),
        chatApi.directMessages(widget.threadId),
      ]);
      final hist = results[1];
      if (!mounted) return;
      setState(() {
        _applyMeta(results[0]['conversation'] as Map<String, dynamic>?);
        _thread.replaceAll(_parse(hist['messages']));
        _nextCursor = hist['nextCursor'] as String?;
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

  void _connect() {
    final link = ChatLiveLink(
      join: () => ChatSocket.joinDm(widget.threadId),
      leave: () => ChatSocket.leaveDm(widget.threadId),
      onMessage: (message, payload) {
        if (payload['kind'] == 'TABLE') return;
        if (message['threadId'] != widget.threadId) return;
        _merge(_line(message, live: true));
      },
      onResync: _resync,
      extraEvents: {
        'direct.updated': (data) {
          if (data is Map && data['threadId'] == widget.threadId) _refreshMeta();
        },
      },
    );
    _link = link;
    link.start();
    setState(() {});
  }

  Future<void> _refreshMeta() async {
    try {
      final meta = await chatApi.directThread(widget.threadId);
      if (!mounted) return;
      setState(
        () => _applyMeta(meta['conversation'] as Map<String, dynamic>?),
      );
    } catch (_) {}
  }

  Future<void> _resync() async {
    unawaited(_refreshMeta());
    try {
      final hist = await chatApi.directMessages(widget.threadId);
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
      final hist =
          await chatApi.directMessages(widget.threadId, cursor: cursor);
      if (!mounted) return;
      setState(() {
        _thread.prepend(_parse(hist['messages']));
        _nextCursor = hist['nextCursor'] as String?;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  void _merge(ChatLine line) {
    if (!mounted) return;
    if (_thread.upsert(line)) {
      setState(() {
        // They can only write after accepting — so my request is accepted.
        if (!line.isYou && _status == 'PENDING' && !_incoming) {
          _status = 'ACTIVE';
        }
      });
      _markSeen();
    }
  }

  void _markSeen() =>
      ChatReadMarks.markSeen('dm', widget.threadId, _thread.lastServerAt);

  bool get _hasMine => _thread.lines
      .any((l) => l.isYou && l.state != ChatSendState.failed);

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _send([ChatLine? retry]) async {
    final text = retry?.text ?? _controller.text.trim();
    if (text.isEmpty) return;
    final cid = retry?.clientId ?? newClientMessageId('d');

    setState(() {
      if (retry == null) {
        _controller.clear();
        final now = DateTime.now();
        _thread.addPending(
          ChatLine(
            id: cid,
            clientId: cid,
            senderId: 'me',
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
      final res = await chatApi.sendDirectMessage(
        threadId: widget.threadId,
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
      setState(() => _thread.setState(cid, ChatSendState.failed));
      showNytoToast(context, e.message, error: true);
      if (e.statusCode == 403) unawaited(_refreshMeta());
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

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() => _accepting = true);
    try {
      await chatApi.acceptDirect(widget.threadId);
      if (!mounted) return;
      setState(() {
        _incoming = false;
        _status = 'ACTIVE';
      });
      showNytoToast(context, 'You and $_name can chat now');
      _focus.requestFocus();
    } on ApiException catch (e) {
      if (mounted) showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showNytoToast(context, 'Couldn’t accept right now. Try again.',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _decline() async {
    if (_declining) return;
    final ok = await confirmChatAction(
      context,
      title: 'Decline $_name’s request?',
      message: 'The request is removed from your inbox and you won’t be able '
          'to reply in this chat.',
      confirmLabel: 'Decline',
    );
    if (!ok || !mounted) return;
    setState(() => _declining = true);
    try {
      await chatApi.declineDirect(widget.threadId);
      if (!mounted) return;
      showNytoToast(context, 'Request declined');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) showNytoToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showNytoToast(context, 'Couldn’t decline right now. Try again.',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _declining = false);
    }
  }

  Future<void> _block() async {
    final blocked =
        await blockChatUser(context, userId: widget.peerUserId, name: _name);
    if (blocked && mounted) Navigator.of(context).pop();
  }

  void _report() => reportChatUser(
        context,
        userId: widget.peerUserId,
        name: _name,
        where: 'Private chat ${widget.threadId}',
      );

  void _showActions() {
    showChatActions(
      context,
      title: _name,
      subtitle: 'Private chat · from a NYTO table',
      leading: ChatAvatar(name: _name, seed: widget.peerUserId, size: 44),
      actions: [
        ChatSheetAction(
          icon: Icons.flag_outlined,
          label: 'Report $_name',
          detail: 'Goes to the NYTO team, not to them.',
          onTap: _report,
        ),
        ChatSheetAction(
          icon: Icons.block_rounded,
          label: 'Block $_name',
          detail: 'They won’t be able to message you.',
          destructive: true,
          onTap: _block,
        ),
      ],
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  String get _subtitle {
    if (_loading) return 'Private chat';
    if (_incoming) return 'Message request';
    return switch (_status) {
      'ACTIVE' => 'Private chat',
      'DECLINED' => 'Chat closed',
      _ => _hasMine ? 'Request sent · waiting for $_name' : 'New private chat',
    };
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
              title: _name,
              subtitle: _subtitle,
              avatar: ChatAvatar(
                name: _name,
                seed: widget.peerUserId,
                size: 40,
              ),
              link: _link?.state,
              actions: [
                NytoIconButton(
                  icon: Icons.more_horiz_rounded,
                  tooltip: 'Report or block',
                  onPressed: _showActions,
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
            title: 'Couldn’t open this chat',
            message: _error!,
            onRetry: _bootstrap,
          ),
        ],
      );
    }
    return ChatMessageList(
      controller: _scroll,
      lines: _thread.lines,
      onRetry: (l) => _send(l),
      loadingOlder: _loadingOlder,
      onNearTop: _nextCursor == null ? null : _loadOlder,
      top: _nextCursor == null ? _intro() : null,
    );
  }

  Widget _intro() {
    final line = _incoming
        ? '$_name sat at a table with you and would like to keep talking.'
        : _thread.isEmpty && _status == 'PENDING'
            ? 'You shared a table. Say hello — your first message goes to '
                '$_name as a request.'
            : 'You shared a NYTO table. Only the two of you can see this '
                'chat.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.lg,
        NytoSpace.lg,
        NytoSpace.lg,
        NytoSpace.md,
      ),
      child: Column(
        children: [
          ChatAvatar(name: _name, seed: widget.peerUserId, size: 64),
          const SizedBox(height: NytoSpace.sm),
          Text(_name, style: NytoText.title3),
          const SizedBox(height: NytoSpace.xxs),
          Text(line, textAlign: TextAlign.center, style: NytoText.footnote),
        ],
      ),
    );
  }

  Widget _footer() {
    if (_incoming) return _requestPanel();
    if (_status == 'DECLINED') {
      return const SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: NytoSpace.sm),
          child: ChatNotice(
            icon: Icons.lock_outline_rounded,
            text: 'This chat is closed.',
          ),
        ),
      );
    }
    if (_status == 'PENDING' && _hasMine) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: NytoSpace.sm),
          child: ChatNotice(
            icon: Icons.hourglass_empty_rounded,
            text: 'Request sent. You can keep talking once $_name accepts.',
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_status == 'PENDING')
          ChatNotice(
            icon: Icons.mark_chat_read_outlined,
            text: 'Your first message goes as a request. $_name can accept '
                'or decline.',
          ),
        ChatComposer(
          controller: _controller,
          focusNode: _focus,
          hint: _status == 'PENDING' ? 'Say hello to $_name' : 'Message',
          onSend: _send,
        ),
      ],
    );
  }

  Widget _requestPanel() {
    return Container(
      decoration: const BoxDecoration(
        color: NytoColors.surfaceElevated,
        border: Border(top: BorderSide(color: NytoColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.gutter,
        NytoSpace.md,
        NytoSpace.gutter,
        NytoSpace.xs,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$_name wants to keep talking', style: NytoText.bodyStrong),
            const SizedBox(height: 2),
            Text(
              'Accept to reply. Decline removes the request from your inbox.',
              style: NytoText.footnote,
            ),
            const SizedBox(height: NytoSpace.md),
            Row(
              children: [
                Expanded(
                  child: NytoButton.secondary(
                    label: 'Decline',
                    size: NytoButtonSize.medium,
                    loading: _declining,
                    onPressed: _accepting ? null : _decline,
                  ),
                ),
                const SizedBox(width: NytoSpace.sm),
                Expanded(
                  child: NytoButton(
                    label: 'Accept',
                    size: NytoButtonSize.medium,
                    loading: _accepting,
                    onPressed: _declining ? null : _accept,
                  ),
                ),
              ],
            ),
            Center(
              child: NytoButton.text(
                label: 'Report or block',
                onPressed: _showActions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
