import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/chat/chat_ui.dart' show ChatLiveLink, reportChatUser;
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/chats_repository.dart';
import 'package:nyto_app/features/chats/data/conversation_controller.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';

/// One-to-one chat. While a hello is pending the composer is replaced: the
/// sender waits, the receiver accepts or ignores.
class PrivateChatScreen extends StatefulWidget {
  const PrivateChatScreen({super.key, required this.thread});

  final PrivateThread thread;

  static Future<void> open(BuildContext context, PrivateThread thread) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PrivateChatScreen(thread: thread)),
      );

  /// Opens a thread known only by id (from "Who's going").
  static Future<void> openById(BuildContext context, String threadId) async {
    try {
      final thread = await chatsRepository.thread(threadId);
      if (context.mounted) await open(context, thread);
    } catch (e) {
      if (context.mounted) {
        showDsToast(context, e is ApiException ? e.message : 'Couldn’t open the chat.', icon: LucideIcons.circleAlert);
      }
    }
  }

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  late PrivateThread _thread = widget.thread;
  late final ConversationController _chat = ConversationController(
    channel: PrivateChannel(widget.thread.id),
    myId: '',
  );
  ChatLiveLink? _status;
  bool _deciding = false;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_onChat);
    _chat.start();
    // Their acceptance (or a hello back) arrives on my user room.
    _status = ChatLiveLink(
      join: () {},
      leave: () {},
      onMessage: (_, __) {},
      extraEvents: {
        'direct.updated': (data) {
          if (data is Map && data['threadId'] == _thread.id) _reloadThread();
        },
      },
    )..start();
  }

  @override
  void dispose() {
    _status?.dispose();
    _chat.removeListener(_onChat);
    _chat.dispose();
    super.dispose();
  }

  /// Mine = anything not sent by the peer: the thread has only two people,
  /// so no separate lookup of my own id is needed.
  void _onChat() {
    if (!mounted) return;
    final err = _chat.takeSendError();
    if (err != null) showDsToast(context, err, icon: LucideIcons.circleAlert);
    setState(() {});
  }

  bool _isMine(ChatMessage m) => m.senderId != _thread.peerId;

  Future<void> _reloadThread() async {
    try {
      final t = await chatsRepository.thread(_thread.id);
      if (mounted) setState(() => _thread = t);
    } catch (_) {}
  }

  Future<void> _accept() async {
    setState(() => _deciding = true);
    try {
      await chatsRepository.accept(_thread.id);
      HapticFeedback.mediumImpact();
      await _reloadThread();
    } catch (e) {
      if (mounted) showDsToast(context, e is ApiException ? e.message : 'Couldn’t accept. Try again.', icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => _deciding = false);
    }
  }

  Future<void> _ignore() async {
    setState(() => _deciding = true);
    try {
      await chatsRepository.ignore(_thread.id);
      if (!mounted) return;
      showDsToast(context, 'Ignored. ${_thread.peerName} won’t be told.', icon: LucideIcons.eyeOff);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _deciding = false);
        showDsToast(context, e is ApiException ? e.message : 'Couldn’t ignore. Try again.', icon: LucideIcons.circleAlert);
      }
    }
  }

  Future<void> _safety() async {
    final t = _thread;
    final choice = await showDsSheet<String>(
      context,
      title: t.peerName,
      subtitle: 'They won’t be told about either of these.',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsButton('Report ${t.peerName}', icon: LucideIcons.flag, style: DsButtonStyle.outline, onTap: () => Navigator.pop(ctx, 'report')),
          const SizedBox(height: 10),
          DsButton('Block ${t.peerName}', icon: LucideIcons.ban, style: DsButtonStyle.danger, onTap: () => Navigator.pop(ctx, 'block')),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'report') {
      await reportChatUser(context, userId: t.peerId, name: t.peerName, where: 'Private chat');
      return;
    }
    try {
      await chatsRepository.block(t.peerId);
      if (!mounted) return;
      showDsToast(context, '${t.peerName} is blocked', icon: LucideIcons.ban);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showDsToast(context, e is ApiException ? e.message : 'Couldn’t block. Try again.', icon: LucideIcons.circleAlert);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _thread;
    return Theme(
      data: DsTheme.of(Theme.of(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: DsColors.canvas,
          body: Column(
            children: [
              _header(t),
              Expanded(child: _body()),
              if (t.awaitingMe)
                _DecisionBar(name: t.peerName, busy: _deciding, onAccept: _accept, onIgnore: _ignore)
              else
                ChatComposer(
                  hint: 'Message ${t.peerName}…',
                  closedNotice: t.awaitingThem
                      ? 'Hi sent. You can keep chatting once ${t.peerName} says yes.'
                      : null,
                  onSend: (text) => _chat.send(text),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(PrivateThread t) => Container(
        padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 6, 8, 8),
        decoration: const BoxDecoration(
          color: DsColors.card,
          border: Border(bottom: BorderSide(color: DsColors.border)),
        ),
        child: Row(
          children: [
            DsIconButton(LucideIcons.arrowLeft, filled: false, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
            const SizedBox(width: 4),
            PersonAvatar(initial: t.peerInitial, seed: t.peerId, size: 38, vivid: true),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t.peerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.title4.copyWith(fontSize: 16)),
                  if (t.originTitle != null)
                    Text('Met on ${t.originTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.micro.c(DsColors.muted)),
                ],
              ),
            ),
            DsIconButton(LucideIcons.ellipsisVertical, filled: false, tooltip: 'Report or block', onTap: _safety),
          ],
        ),
      );

  Widget _body() {
    final err = _chat.messages.isEmpty ? _chat.error : null;
    if (err != null) {
      return ChatsEmpty(
        icon: LucideIcons.wifiOff,
        title: 'Messages didn’t load',
        body: err,
        action: DsButton('Try again', size: DsButtonSize.md, onTap: _chat.refresh),
      );
    }
    if (_chat.loading) {
      return const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: DsColors.terracotta)));
    }
    return ChatMessageView(
      messages: _chat.messages,
      isMine: _isMine,
      showSenders: false,
      onRetry: (m) => _chat.send(m.body, retry: m),
      onDiscard: _chat.discard,
      onLoadOlder: _chat.hasMore ? _chat.loadOlder : null,
      loadingOlder: _chat.loadingOlder,
    );
  }
}

class _DecisionBar extends StatelessWidget {
  const _DecisionBar({required this.name, required this.busy, required this.onAccept, required this.onIgnore});
  final String name;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(
          color: DsColors.card,
          border: Border(top: BorderSide(color: DsColors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$name would like to chat. Ignoring is silent.', textAlign: TextAlign.center, style: DsText.caption),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: DsButton('Accept & reply', size: DsButtonSize.md, loading: busy, onTap: busy ? null : onAccept)),
                const SizedBox(width: 10),
                DsButton('Ignore', style: DsButtonStyle.soft, size: DsButtonSize.md, onTap: busy ? null : onIgnore),
              ],
            ),
          ],
        ),
      );
}
