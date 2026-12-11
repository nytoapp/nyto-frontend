import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/realtime/chat_socket.dart';
import 'package:nyto_app/features/chat/chat_ui.dart' show ChatLinkState, ChatLiveLink, newClientMessageId;
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/chats_repository.dart';

/// Where one conversation's messages come from and go to. A group chat and a
/// private chat differ only here; the controller and the UI are shared.
abstract interface class ChatChannel {
  /// Live room id; incoming socket events for other rooms are ignored.
  String get roomId;
  Future<MessagePage> load({String? before});
  Future<ChatMessage> send({required String body, required String clientId});
  Future<void> markRead(DateTime at);
  void join();
  void leave();
}

class GroupChannel implements ChatChannel {
  GroupChannel(this.ref, [ChatsRepository? repo]) : _repo = repo ?? chatsRepository;
  final GroupRef ref;
  final ChatsRepository _repo;

  @override
  String get roomId => ref.id;
  @override
  Future<MessagePage> load({String? before}) => _repo.groupMessages(ref, before: before);
  @override
  Future<ChatMessage> send({required String body, required String clientId}) =>
      _repo.sendGroup(ref, body: body, clientId: clientId);
  @override
  Future<void> markRead(DateTime at) => _repo.markGroupRead(ref, at: at);
  @override
  void join() => ref.kind == GroupKind.table ? ChatSocket.joinTable(ref.id) : ChatSocket.joinMeetup(ref.id);
  @override
  void leave() => ref.kind == GroupKind.table ? ChatSocket.leaveTable(ref.id) : ChatSocket.leaveMeetup(ref.id);
}

class PrivateChannel implements ChatChannel {
  PrivateChannel(this.threadId, [ChatsRepository? repo]) : _repo = repo ?? chatsRepository;
  final String threadId;
  final ChatsRepository _repo;

  @override
  String get roomId => threadId;
  @override
  Future<MessagePage> load({String? before}) => _repo.threadMessages(threadId, before: before);
  @override
  Future<ChatMessage> send({required String body, required String clientId}) =>
      _repo.sendPrivate(threadId, body: body, clientId: clientId);
  @override
  Future<void> markRead(DateTime at) => _repo.markThreadRead(threadId, at: at);
  @override
  void join() => ChatSocket.joinDm(threadId);
  @override
  void leave() => ChatSocket.leaveDm(threadId);
}

/// One open conversation: history with paging, optimistic sends that survive
/// retries, live messages, and read marks.
///
/// Messages are kept oldest → newest and de-duplicated by server id. A sent
/// message is matched back to its optimistic copy by client id, whichever of
/// the HTTP reply and the socket event arrives first.
class ConversationController extends ChangeNotifier {
  ConversationController({
    required this.channel,
    required this.myId,
  });

  final ChatChannel channel;

  /// The signed-in member, for "mine" bubbles. Updated once the roster loads.
  String myId;

  final List<ChatMessage> _messages = [];
  final Set<String> _serverIds = {};
  String? _cursor;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingOlder = false;
  String? _error;
  /// Last send failure the screen should explain (e.g. "chat has closed").
  String? _sendError;
  ChatLiveLink? _link;
  Timer? _readDebounce;
  DateTime? _readUpTo;
  bool _disposed = false;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingOlder => _loadingOlder;
  String? get error => _error;
  /// The last send failure, once: reading it clears it, so a screen shows
  /// each failure a single time however often it rebuilds.
  String? takeSendError() {
    final e = _sendError;
    _sendError = null;
    return e;
  }
  ValueListenable<ChatLinkState>? get linkState => _link?.state;

  bool isMine(ChatMessage m) => m.senderId == myId;

  Future<void> start() async {
    await refresh();
    _startLive();
  }

  Future<void> refresh() async {
    try {
      final page = await channel.load();
      if (_disposed) return;
      // Keep anything still in flight; replace the rest with the server view.
      final pending = _messages.where((m) => m.state != SendState.sent).toList();
      _messages
        ..clear()
        ..addAll(page.messages);
      _serverIds
        ..clear()
        ..addAll(page.messages.map((m) => m.id));
      for (final p in pending) {
        if (!page.messages.any((m) => m.clientId != null && m.clientId == p.clientId)) {
          _messages.add(p);
        }
      }
      _cursor = page.nextCursor;
      _hasMore = page.nextCursor != null;
      _error = null;
      _markReadSoon();
    } catch (e) {
      _error = _describe(e);
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<void> loadOlder() async {
    final cursor = _cursor;
    if (_loadingOlder || cursor == null) return;
    _loadingOlder = true;
    _notify();
    try {
      final page = await channel.load(before: cursor);
      final older = page.messages.where((m) => _serverIds.add(m.id)).toList();
      _messages.insertAll(0, older);
      _cursor = page.nextCursor;
      _hasMore = page.nextCursor != null;
    } catch (_) {
      // Paging fails quietly; scrolling up again retries.
    } finally {
      _loadingOlder = false;
      _notify();
    }
  }

  /// Sends [text], or re-sends a failed [retry] with its original client id
  /// so the server can de-duplicate if the first attempt did land.
  Future<void> send(String text, {ChatMessage? retry}) async {
    final body = (retry?.body ?? text).trim();
    if (body.isEmpty) return;
    final clientId = retry?.clientId ?? newClientMessageId('m');
    _sendError = null;

    if (retry != null) {
      _replaceWhere((m) => m.clientId == clientId, (m) => m.copyWith(state: SendState.sending));
    } else {
      _messages.add(ChatMessage(
        id: clientId,
        body: body,
        at: DateTime.now(),
        senderId: myId,
        senderName: 'You',
        senderInitial: 'Y',
        clientId: clientId,
        state: SendState.sending,
      ));
    }
    _notify();

    try {
      final saved = await channel.send(body: body, clientId: clientId);
      _accept(saved, clientId: clientId);
    } catch (e) {
      _replaceWhere((m) => m.clientId == clientId && m.state != SendState.sent,
          (m) => m.copyWith(state: SendState.failed));
      _sendError = _describe(e);
      _notify();
    }
  }

  /// Drops a failed message the member chose not to retry.
  void discard(ChatMessage m) {
    _messages.removeWhere((x) => x.clientId == m.clientId && x.state == SendState.failed);
    _notify();
  }

  void _startLive() {
    final link = ChatLiveLink(
      join: channel.join,
      leave: channel.leave,
      onMessage: (json, payload) {
        final room = json['tableId'] ?? json['threadId'] ?? payload['conversationId'];
        if (room != null && room != channel.roomId) return;
        final m = ChatMessage.fromJson(json);
        _accept(m, clientId: m.clientId);
        if (!isMine(m)) _markReadSoon();
      },
      onResync: refresh,
    );
    _link = link;
    link.start();
  }

  void _accept(ChatMessage saved, {String? clientId}) {
    if (_disposed) return;
    final i = clientId == null ? -1 : _messages.indexWhere((m) => m.clientId == clientId && m.id == clientId);
    if (i >= 0) {
      if (_serverIds.add(saved.id)) {
        _messages[i] = saved;
      } else {
        _messages.removeAt(i); // The socket copy already landed.
      }
    } else if (_serverIds.add(saved.id)) {
      _messages.add(saved);
      _messages.sort((a, b) => a.at.compareTo(b.at));
    }
    _notify();
  }

  void _replaceWhere(bool Function(ChatMessage) test, ChatMessage Function(ChatMessage) map) {
    for (var i = 0; i < _messages.length; i++) {
      if (test(_messages[i])) _messages[i] = map(_messages[i]);
    }
  }

  /// Read marks are batched: one request a second at most, never backwards.
  void _markReadSoon() {
    final newest = _messages.lastWhere((m) => m.state == SendState.sent, orElse: () => _none).at;
    if (identical(newest, _none.at)) return;
    if (_readUpTo != null && !newest.isAfter(_readUpTo!)) return;
    _readUpTo = newest;
    _readDebounce?.cancel();
    _readDebounce = Timer(const Duration(seconds: 1), () => channel.markRead(newest));
  }

  static final _none = ChatMessage(
    id: '',
    body: '',
    at: DateTime.fromMillisecondsSinceEpoch(0),
    senderId: '',
    senderName: '',
    senderInitial: '',
  );

  static String _describe(Object e) => switch (e) {
        ApiException(:final message) => message,
        TimeoutException() => 'The connection is slow. Check your network and try again.',
        _ => 'Couldn’t reach NYTO. Check your connection and try again.',
      };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _readDebounce?.cancel();
    final upTo = _readUpTo;
    if (upTo != null) channel.markRead(upTo);
    _link?.dispose();
    super.dispose();
  }
}
