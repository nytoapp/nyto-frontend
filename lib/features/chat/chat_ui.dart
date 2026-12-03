import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/core/api/chat_api.dart';
import 'package:nyto_app/core/api/nyto_api.dart';
import 'package:nyto_app/core/format.dart';
import 'package:nyto_app/core/realtime/chat_socket.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// Shared building blocks for the Chats tab and the three chat screens
/// (table, direct, meetup). Owned by the chat feature; everything here is
/// built from the NYTO kit in `nyto_ui.dart`.

// ═══════════════════════════════════════════════════════════════════════════
// Time
// ═══════════════════════════════════════════════════════════════════════════

abstract final class ChatTime {
  static const _weekdaysLong = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// "8:05 PM"
  static String clock(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _daysAgo(DateTime d, DateTime now) =>
      _dateOnly(now).difference(_dateOnly(d)).inDays;

  /// Day separator inside a thread: Today · Yesterday · Monday · Sat, 5 Dec.
  static String dayLabel(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final ago = _daysAgo(d, n);
    if (ago == 0) return 'Today';
    if (ago == 1) return 'Yesterday';
    if (ago > 1 && ago < 7) return _weekdaysLong[d.weekday - 1];
    final base = NytoFormat.dayDate(d);
    return d.year == n.year ? base : '$base ${d.year}';
  }

  /// Right-hand stamp in the chat list: 8:05 PM · Yesterday · Mon · 5 Dec.
  static String listStamp(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final ago = _daysAgo(d, n);
    if (ago <= 0) return clock(d);
    if (ago == 1) return 'Yesterday';
    if (ago < 7) return NytoFormat.weekdayShort(d);
    return '${d.day} ${NytoFormat.monthShort(d)}';
  }

  /// "Sat, 5 Dec · 8:00 PM"
  static String event(DateTime d) => '${NytoFormat.dayDate(d)} · ${clock(d)}';

  static DateTime? parse(Object? iso) {
    if (iso is! String || iso.isEmpty) return null;
    return DateTime.tryParse(iso)?.toLocal();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Message model + merge logic (optimistic send, idempotent by client id)
// ═══════════════════════════════════════════════════════════════════════════

enum ChatSendState { sent, sending, failed }

class ChatLine {
  const ChatLine({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.createdAt,
    required this.isYou,
    this.clientId,
    this.state = ChatSendState.sent,
    this.arrivedAt,
  });

  /// Server id, or the client id while the message is still pending.
  final String id;

  /// Client-generated id sent as `clientMessageId` — the idempotency key.
  final String? clientId;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime createdAt;
  final bool isYou;
  final ChatSendState state;

  /// Set when the line arrived live (not from history) — drives the
  /// entrance animation.
  final DateTime? arrivedAt;

  /// Stable widget key: a pending bubble keeps its identity when the server
  /// copy replaces it, so it never re-animates or jumps.
  String get key => clientId ?? id;

  bool get pending => state != ChatSendState.sent;

  ChatLine copyWith({ChatSendState? state, DateTime? arrivedAt}) => ChatLine(
        id: id,
        clientId: clientId,
        senderId: senderId,
        senderName: senderName,
        text: text,
        createdAt: createdAt,
        isYou: isYou,
        state: state ?? this.state,
        arrivedAt: arrivedAt ?? this.arrivedAt,
      );

  /// Parses the API/socket message shape shared by table, DM and meetup
  /// chats (`sender` may be a brief or a raw user row).
  factory ChatLine.fromJson(
    Map<String, dynamic> json, {
    required bool Function(String senderId) isMine,
    bool live = false,
  }) {
    final sender = json['sender'];
    final s = sender is Map ? sender.cast<String, dynamic>() : null;
    final senderId =
        (s?['id'] as String?) ?? (json['senderId'] as String?) ?? '';
    final rawName = (s?['firstName'] as String?)?.trim();
    final fullName = (s?['fullName'] as String?)?.trim();
    final name = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (fullName != null && fullName.isNotEmpty ? fullName : 'Guest');
    final created = ChatTime.parse(json['createdAt']) ?? DateTime.now();
    final mine = senderId.isNotEmpty && isMine(senderId);
    return ChatLine(
      id: json['id'] as String? ?? 'local_${created.microsecondsSinceEpoch}',
      clientId: json['clientMessageId'] as String?,
      senderId: senderId,
      senderName: mine ? 'You' : name,
      text: json['body'] as String? ?? '',
      createdAt: created,
      isYou: mine,
      arrivedAt: live ? DateTime.now() : null,
    );
  }
}

/// Client message id: unique, 8–64 chars (backend limit), stable across
/// retries of the same message so a resend never duplicates.
String newClientMessageId(String prefix) {
  final r = math.Random().nextInt(0x7fffffff).toRadixString(36);
  return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$r';
}

/// Ordered message store with id de-duplication and optimistic lines.
class ChatThread {
  final lines = <ChatLine>[];
  final _seen = <String>{};

  bool get isEmpty => lines.isEmpty;

  DateTime? get lastServerAt {
    for (var i = lines.length - 1; i >= 0; i--) {
      if (!lines[i].pending) return lines[i].createdAt;
    }
    return null;
  }

  void replaceAll(Iterable<ChatLine> history) {
    final pending = lines.where((l) => l.pending).toList();
    lines.clear();
    _seen.clear();
    for (final l in history) {
      if (_seen.add(l.id)) lines.add(l);
    }
    // Keep unsent bubbles unless the server already has them.
    for (final p in pending) {
      if (!lines.any((l) => l.clientId != null && l.clientId == p.clientId)) {
        lines.add(p);
      }
    }
  }

  /// Older page (chronological) goes in front.
  void prepend(Iterable<ChatLine> older) {
    final fresh = <ChatLine>[];
    for (final l in older) {
      if (_seen.add(l.id)) fresh.add(l);
    }
    lines.insertAll(0, fresh);
  }

  /// Merges a server message. Replaces a matching pending line (same client
  /// id) in place. Returns true when the list changed.
  bool upsert(ChatLine line) {
    final cid = line.clientId;
    if (cid != null) {
      final i = lines.indexWhere((l) => l.pending && l.clientId == cid);
      if (i >= 0) {
        if (_seen.contains(line.id)) {
          lines.removeAt(i);
        } else {
          _seen.add(line.id);
          lines[i] = line.copyWith(arrivedAt: lines[i].arrivedAt);
        }
        return true;
      }
    }
    if (!_seen.add(line.id)) return false;
    // Keep chronological order for confirmed lines; pending stay last.
    var at = lines.length;
    while (at > 0 &&
        (lines[at - 1].pending ||
            lines[at - 1].createdAt.isAfter(line.createdAt))) {
      at--;
    }
    lines.insert(at, line);
    return true;
  }

  void addPending(ChatLine line) => lines.add(line);

  void setState(String clientId, ChatSendState state) {
    final i = lines.indexWhere((l) => l.clientId == clientId && l.pending);
    if (i >= 0) lines[i] = lines[i].copyWith(state: state);
  }

  void removePending(String clientId) =>
      lines.removeWhere((l) => l.pending && l.clientId == clientId);
}

// ═══════════════════════════════════════════════════════════════════════════
// Read marks (local only — the API has no unread counts yet)
// ═══════════════════════════════════════════════════════════════════════════

abstract final class ChatReadMarks {
  static SharedPreferences? _prefs;

  static String _key(String kind, String id) => 'nyto.chat.seen.$kind.$id';

  static Future<void> warm() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {}
  }

  static DateTime? seen(String kind, String id) {
    final raw = _prefs?.getString(_key(kind, id));
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// True when the latest activity is newer than the last time it was open.
  static bool isUnread(String kind, String id, DateTime? lastAt) {
    if (lastAt == null || _prefs == null) return false;
    final s = seen(kind, id);
    return s == null || lastAt.isAfter(s);
  }

  static Future<void> markSeen(String kind, String id, DateTime? at) async {
    if (at == null || id.isEmpty) return;
    await warm();
    final prefs = _prefs;
    if (prefs == null) return;
    final prev = seen(kind, id);
    if (prev != null && !at.isAfter(prev)) return;
    await prefs.setString(_key(kind, id), at.toUtc().toIso8601String());
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Realtime link — scoped listeners, rejoin + resync on reconnect
// ═══════════════════════════════════════════════════════════════════════════

enum ChatLinkState { connecting, live, reconnecting, offline }

/// Wraps the shared [ChatSocket] for one screen. Each screen removes only its
/// own handlers (never `off(event)` for everyone), rejoins its room after a
/// reconnect and asks the screen to resync missed messages.
class ChatLiveLink {
  ChatLiveLink({
    required this.join,
    required this.leave,
    required this.onMessage,
    this.onResync,
    this.extraEvents = const {},
  });

  final void Function() join;
  final void Function() leave;
  final void Function(Map<String, dynamic> message, Map payload) onMessage;
  final VoidCallback? onResync;
  final Map<String, void Function(dynamic data)> extraEvents;

  final state = ValueNotifier<ChatLinkState>(ChatLinkState.connecting);
  final _disposers = <void Function()>[];
  bool _everLive = false;
  bool _disposed = false;

  Future<void> start() async {
    try {
      final existing = ChatSocket.socket;
      final io.Socket socket = existing != null && existing.active
          ? existing
          : await ChatSocket.connect();
      if (_disposed) return;
      _disposers
        ..add(socket.on('message.created', _handleMessage))
        ..add(socket.on('connect', (_) => _onConnect()))
        ..add(socket.on('disconnect', (_) => _set(ChatLinkState.reconnecting)))
        ..add(socket.on('connect_error', (_) => _set(ChatLinkState.reconnecting)));
      for (final e in extraEvents.entries) {
        _disposers.add(socket.on(e.key, e.value));
      }
      join(); // Buffered by the client until the socket is connected.
      if (socket.connected) {
        _everLive = true;
        _set(ChatLinkState.live);
      }
    } catch (_) {
      _set(ChatLinkState.offline);
    }
  }

  void _onConnect() {
    final wasDropped = _everLive;
    _everLive = true;
    _set(ChatLinkState.live);
    if (wasDropped) {
      join(); // Server rooms are per-connection.
      onResync?.call();
    }
  }

  void _handleMessage(dynamic data) {
    if (_disposed || data is! Map) return;
    final payload = data['payload'];
    if (payload is! Map) return;
    final message = payload['message'];
    if (message is! Map) return;
    onMessage(message.cast<String, dynamic>(), payload);
  }

  void _set(ChatLinkState s) {
    if (!_disposed) state.value = s;
  }

  void dispose() {
    _disposed = true;
    for (final d in _disposers) {
      d();
    }
    _disposers.clear();
    leave();
    state.dispose();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Avatars
// ═══════════════════════════════════════════════════════════════════════════

enum _Tone { tint, sand, forest, ink }

_Tone _toneFor(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _Tone.values[h % _Tone.values.length];
}

String chatInitial(String name) {
  final t = name.trim();
  return t.isEmpty ? '?' : t.characters.first.toUpperCase();
}

/// Initial on a tinted circle. Tone is stable per person (seeded by id).
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.name,
    required this.seed,
    this.size = 44,
    this.ring = false,
  });

  final String name;
  final String seed;
  final double size;

  /// White ring — used when avatars overlap.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(seed);
    final (Color? bg, Gradient? grad, Color fg) = switch (tone) {
      _Tone.tint => (NytoColors.ctaTint, null, NytoColors.ctaDeep),
      _Tone.sand => (NytoColors.surfaceHighlight, null, NytoColors.headline),
      _Tone.forest => (null, NytoGradients.bubble, Colors.white),
      _Tone.ink => (NytoColors.primaryCta, null, Colors.white),
    };
    final initial = chatInitial(name);
    final serif = size >= 40;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
          gradient: grad,
          border: ring
              ? Border.all(color: NytoColors.surfaceElevated, width: 2)
              : null,
        ),
        child: Text(
          initial,
          style: serif
              ? NytoText.title3.copyWith(fontSize: size * 0.42, color: fg)
              : NytoText.label.copyWith(
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
        ),
      ),
    );
  }
}

/// Two overlapping circles — reads as "a group" at a glance.
class ChatGroupAvatar extends StatelessWidget {
  const ChatGroupAvatar({
    super.key,
    required this.label,
    this.icon = Icons.restaurant_rounded,
    this.size = 52,
    this.muted = false,
  });

  /// Front circle shows this initial (venue / meetup).
  final String label;
  final IconData icon;
  final double size;

  /// Ended chats go quiet.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final front = size * 0.74;
    final back = size * 0.6;
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: back,
                height: back,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: muted ? NytoColors.surfaceSoft : NytoColors.ctaTint,
                ),
                child: Icon(
                  icon,
                  size: back * 0.46,
                  color: muted ? NytoColors.muted : NytoColors.cta,
                ),
              ),
            ),
            Positioned(
              left: 0,
              bottom: 0,
              child: Container(
                width: front,
                height: front,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: muted ? null : NytoGradients.bubble,
                  color: muted ? NytoColors.surfaceHighlight : null,
                  border: Border.all(color: NytoColors.ground, width: 2.5),
                ),
                child: Text(
                  chatInitial(label),
                  style: NytoText.title3.copyWith(
                    fontSize: front * 0.42,
                    color: muted ? NytoColors.subtext : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Screen chrome
// ═══════════════════════════════════════════════════════════════════════════

/// Compact chat header: back · avatar · title/subtitle · actions.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.avatar,
    this.actions = const [],
    this.onTitleTap,
    this.link,
  });

  final String title;
  final String subtitle;
  final Widget avatar;
  final List<Widget> actions;
  final VoidCallback? onTitleTap;

  /// When given, the subtitle reads "Reconnecting…" while the socket is down.
  final ValueListenable<ChatLinkState>? link;

  @override
  Widget build(BuildContext context) {
    Widget sub(ChatLinkState? s) {
      final down = s == ChatLinkState.reconnecting;
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: down
            ? Row(
                key: const ValueKey('down'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: NytoColors.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('Reconnecting…', style: NytoText.caption),
                ],
              )
            : Text(
                subtitle,
                key: ValueKey(subtitle),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.caption.copyWith(color: NytoColors.subtext),
              ),
      );
    }

    final titleBlock = Row(
      children: [
        avatar,
        const SizedBox(width: NytoSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NytoText.headline,
              ),
              const SizedBox(height: 2),
              if (link == null)
                sub(null)
              else
                ValueListenableBuilder<ChatLinkState>(
                  valueListenable: link!,
                  builder: (_, s, __) => sub(s),
                ),
            ],
          ),
        ),
      ],
    );

    return Container(
      decoration: const BoxDecoration(
        color: NytoColors.ground,
        border: Border(bottom: BorderSide(color: NytoColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.sm,
        NytoSpace.xxs,
        NytoSpace.sm,
        NytoSpace.xs,
      ),
      child: Row(
        children: [
          const NytoBackButton(),
          const SizedBox(width: NytoSpace.xxs),
          Expanded(
            child: onTitleTap == null
                ? titleBlock
                : Semantics(
                    button: true,
                    label: '$title. Details',
                    excludeSemantics: false,
                    child: NytoPressable(
                      onTap: onTitleTap,
                      scale: 0.99,
                      child: titleBlock,
                    ),
                  ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Slim notice that sits above the composer (or replaces it).
class ChatNotice extends StatelessWidget {
  const ChatNotice({
    super.key,
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        NytoSpace.md,
        NytoSpace.xs,
        NytoSpace.md,
        0,
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: NytoColors.surfaceElevated,
        borderRadius: BorderRadius.circular(NytoRadius.input),
        border: Border.all(color: NytoColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: NytoColors.subtext),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: NytoText.footnote)),
          if (actionLabel != null) ...[
            const SizedBox(width: NytoSpace.xs),
            NytoButton.text(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// Banner under the header while the realtime link is down.
class ChatLinkBanner extends StatelessWidget {
  const ChatLinkBanner({super.key, required this.link});

  final ValueListenable<ChatLinkState> link;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ChatLinkState>(
      valueListenable: link,
      builder: (context, s, _) {
        // Reconnecting shows in the header subtitle; this banner is for when
        // live updates couldn't start at all.
        final text = s == ChatLinkState.offline
            ? 'Live updates are off. Messages still send — reopen the chat '
                'to catch up.'
            : null;
        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: text == null
              ? const SizedBox(width: double.infinity)
              : Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    color: NytoColors.surfaceSoft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: NytoSpace.gutter,
                      vertical: NytoSpace.xs,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 15,
                          color: NytoColors.subtext,
                        ),
                        const SizedBox(width: NytoSpace.xs),
                        Expanded(
                          child: Text(
                            text,
                            style: NytoText.caption
                                .copyWith(color: NytoColors.subtext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Thread: items, bubbles, separators
// ═══════════════════════════════════════════════════════════════════════════

const _groupGap = Duration(minutes: 5);

bool _joins(ChatLine a, ChatLine b) =>
    a.senderId == b.senderId &&
    a.isYou == b.isYou &&
    ChatTime.sameDay(a.createdAt, b.createdAt) &&
    b.createdAt.difference(a.createdAt).abs() < _groupGap;

sealed class _Item {
  const _Item();
}

class _DayItem extends _Item {
  const _DayItem(this.day);
  final DateTime day;
}

class _LineItem extends _Item {
  const _LineItem(this.line, {required this.joinPrev, required this.joinNext});
  final ChatLine line;
  final bool joinPrev;
  final bool joinNext;
}

List<_Item> _itemsFor(List<ChatLine> lines) {
  final out = <_Item>[];
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final prev = i > 0 ? lines[i - 1] : null;
    final next = i + 1 < lines.length ? lines[i + 1] : null;
    if (prev == null || !ChatTime.sameDay(prev.createdAt, l.createdAt)) {
      out.add(_DayItem(l.createdAt));
    }
    out.add(
      _LineItem(
        l,
        joinPrev: prev != null && _joins(prev, l),
        joinNext: next != null && _joins(l, next),
      ),
    );
  }
  return out;
}

/// Reverse-anchored message list: stays pinned to the newest message when the
/// keyboard opens or a message arrives. Shows a "latest" pill when scrolled
/// away, and an optional [top] block above the oldest message.
class ChatMessageList extends StatefulWidget {
  const ChatMessageList({
    super.key,
    required this.controller,
    required this.lines,
    required this.onRetry,
    this.group = false,
    this.top,
    this.loadingOlder = false,
    this.onNearTop,
    this.onSender,
  });

  final ScrollController controller;
  final List<ChatLine> lines;
  final void Function(ChatLine line) onRetry;

  /// Group chats: someone's name or avatar was tapped.
  final void Function(ChatLine line)? onSender;

  /// Group chats show names and avatars for other people.
  final bool group;
  final Widget? top;
  final bool loadingOlder;

  /// Called when the oldest loaded message comes into view.
  final VoidCallback? onNearTop;

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  bool _away = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant ChatMessageList old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final c = widget.controller;
    if (!c.hasClients) return;
    final p = c.position;
    final away = p.pixels > 320;
    if (away != _away) setState(() => _away = away);
    if (widget.onNearTop != null && p.pixels >= p.maxScrollExtent - 240) {
      widget.onNearTop!();
    }
  }

  void _jump() {
    final c = widget.controller;
    if (!c.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      c.jumpTo(0);
    } else {
      c.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _itemsFor(widget.lines);
    final hasTop = widget.top != null || widget.loadingOlder;
    final count = items.length + (hasTop ? 1 : 0);

    return Stack(
      children: [
        ListView.builder(
          controller: widget.controller,
          reverse: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.md,
            NytoSpace.md,
            NytoSpace.md,
            NytoSpace.md,
          ),
          itemCount: count,
          itemBuilder: (context, i) {
            if (hasTop && i == count - 1) {
              return Column(
                children: [
                  if (widget.loadingOlder)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: NytoSpace.md),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: NytoColors.muted,
                          ),
                        ),
                      ),
                    ),
                  if (widget.top != null) widget.top!,
                ],
              );
            }
            final item = items[items.length - 1 - i];
            return switch (item) {
              _DayItem(:final day) => ChatDaySeparator(
                  key: ValueKey('day_${day.year}_${day.month}_${day.day}'),
                  day: day,
                ),
              _LineItem(:final line, :final joinPrev, :final joinNext) =>
                ChatEntrance(
                  key: ValueKey(line.key),
                  arrivedAt: line.arrivedAt,
                  child: ChatBubbleRow(
                    line: line,
                    group: widget.group,
                    joinPrev: joinPrev,
                    joinNext: joinNext,
                    onRetry: () => widget.onRetry(line),
                    onSenderTap: widget.onSender == null || line.isYou
                        ? null
                        : () => widget.onSender!(line),
                  ),
                ),
            };
          },
        ),
        Positioned(
          right: NytoSpace.md,
          bottom: NytoSpace.sm,
          child: IgnorePointer(
            ignoring: !_away,
            child: AnimatedOpacity(
              opacity: _away ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: Semantics(
                button: true,
                label: 'Jump to latest message',
                excludeSemantics: true,
                child: NytoPressable(
                  onTap: _jump,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: NytoColors.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: NytoColors.border),
                      boxShadow: NytoShadow.float,
                    ),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: NytoColors.headline,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fade + 8px rise for messages that just arrived (≤200ms). Static for
/// history and when the OS asks for reduced motion.
class ChatEntrance extends StatefulWidget {
  const ChatEntrance({super.key, required this.child, this.arrivedAt});

  final Widget child;
  final DateTime? arrivedAt;

  @override
  State<ChatEntrance> createState() => _ChatEntranceState();
}

class _ChatEntranceState extends State<ChatEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    final at = widget.arrivedAt;
    final recent = at != null &&
        DateTime.now().difference(at) < const Duration(milliseconds: 800);
    if (recent && !MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0;
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1 - a.value) * 8),
          child: child,
        ),
      ),
    );
  }
}

class ChatDaySeparator extends StatelessWidget {
  const ChatDaySeparator({super.key, required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NytoSpace.sm),
      child: Semantics(
        header: true,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: NytoColors.surfaceSoft,
              borderRadius: BorderRadius.circular(NytoRadius.pill),
            ),
            child: Text(
              ChatTime.dayLabel(day),
              style: NytoText.caption.copyWith(
                color: NytoColors.subtext,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One message: bubble with grouped corners + tail, sender name / avatar in
/// group chats, time under the last bubble of a run, sending / failed state.
class ChatBubbleRow extends StatelessWidget {
  const ChatBubbleRow({
    super.key,
    required this.line,
    required this.group,
    required this.joinPrev,
    required this.joinNext,
    required this.onRetry,
    this.onSenderTap,
  });

  final ChatLine line;
  final bool group;
  final bool joinPrev;
  final bool joinNext;
  final VoidCallback onRetry;

  /// Group chats: tapping someone's name or avatar (report / block / DM).
  final VoidCallback? onSenderTap;

  static const _r = Radius.circular(20);
  static const _joined = Radius.circular(6);
  static const _tail = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final me = line.isYou;
    final failed = line.state == ChatSendState.failed;
    final sending = line.state == ChatSendState.sending;
    final showAvatar = group && !me;
    final showName = group && !me && !joinPrev;
    final showMeta = !joinNext || line.pending;

    final senderSide = BorderRadius.only(
      topLeft: me ? _r : (joinPrev ? _joined : _r),
      bottomLeft: me ? _r : (joinNext ? _joined : _tail),
      topRight: me ? (joinPrev ? _joined : _r) : _r,
      bottomRight: me ? (joinNext ? _joined : _tail) : _r,
    );

    final maxW = math.min(MediaQuery.sizeOf(context).width * 0.74, 520.0);

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxW),
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
      decoration: BoxDecoration(
        gradient: me ? NytoGradients.bubble : null,
        color: me ? null : NytoColors.surfaceElevated,
        borderRadius: senderSide,
        border: me ? null : Border.all(color: NytoColors.border),
      ),
      child: Text(
        line.text,
        style: NytoText.body.copyWith(
          height: 1.38,
          color: me ? Colors.white : NytoColors.headline,
        ),
      ),
    );

    final meta = failed
        ? Semantics(
            button: true,
            label: 'Not sent. Tap to retry',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRetry,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 14,
                      color: NytoColors.danger,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Not sent · Tap to retry',
                      style: NytoText.caption.copyWith(
                        color: NytoColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        : Text(
            sending ? 'Sending…' : ChatTime.clock(line.createdAt),
            style: NytoText.caption.copyWith(fontSize: 11),
          );

    final column = Column(
      crossAxisAlignment: me ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showName)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSenderTap,
            child: Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text(
                line.senderName,
                style: NytoText.caption.copyWith(
                  color: NytoColors.subtext,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        GestureDetector(
          onTap: failed ? onRetry : null,
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: line.text));
            HapticFeedback.selectionClick();
            showNytoToast(context, 'Message copied');
          },
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: sending ? 0.72 : 1,
            child: bubble,
          ),
        ),
        if (showMeta)
          Padding(
            padding: EdgeInsets.only(
              top: failed ? 0 : 4,
              left: me ? 0 : 4,
              right: me ? 4 : 0,
            ),
            child: meta,
          ),
      ],
    );

    final semanticsLabel =
        '${me ? 'You' : line.senderName}, ${ChatTime.clock(line.createdAt)}: ${line.text}'
        '${failed ? '. Not sent' : sending ? '. Sending' : ''}';

    return Semantics(
      label: semanticsLabel,
      excludeSemantics: !failed && (onSenderTap == null || !showAvatar),
      child: Padding(
        padding: EdgeInsets.only(top: joinPrev ? 2 : NytoSpace.sm),
        child: Row(
          mainAxisAlignment:
              me ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showAvatar) ...[
              SizedBox(
                width: 30,
                child: joinNext
                    ? null
                    : Padding(
                        padding: EdgeInsets.only(bottom: showMeta ? 19 : 0),
                        child: Semantics(
                          button: onSenderTap != null,
                          label: '${line.senderName}. Options',
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onSenderTap,
                            child: ChatAvatar(
                              name: line.senderName,
                              seed: line.senderId,
                              size: 30,
                            ),
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: NytoSpace.xs),
            ],
            if (me && failed)
              const Padding(
                padding: EdgeInsets.only(right: 6, bottom: 30),
                child: Icon(
                  Icons.error_rounded,
                  size: 18,
                  color: NytoColors.danger,
                ),
              ),
            Flexible(child: column),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Composer
// ═══════════════════════════════════════════════════════════════════════════

/// White pill composer + round ink send button (dimmed when empty).
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.onSend,
    this.focusNode,
    this.hint = 'Message',
    this.leading,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;
  final String hint;

  /// Optional button inside the pill, left of the field (e.g. prompts).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: NytoColors.ground,
      padding: const EdgeInsets.fromLTRB(
        NytoSpace.sm,
        NytoSpace.xs,
        NytoSpace.sm,
        NytoSpace.xs,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                decoration: BoxDecoration(
                  color: NytoColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: NytoColors.borderStrong),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (leading != null) leading!,
                    Expanded(
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        // Keep the keyboard up between messages.
                        onEditingComplete: () {},
                        cursorColor: NytoColors.cta,
                        style: NytoText.body.copyWith(height: 1.35),
                        decoration: InputDecoration(
                          hintText: hint,
                          hintStyle:
                              NytoText.body.copyWith(color: NytoColors.muted),
                          counterText: '',
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: EdgeInsets.fromLTRB(
                            leading == null ? 18 : 4,
                            12,
                            14,
                            12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: NytoSpace.xs),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, v, _) {
                final ready = v.text.trim().isNotEmpty;
                return Semantics(
                  button: true,
                  enabled: ready,
                  label: 'Send message',
                  excludeSemantics: true,
                  child: NytoPressable(
                    onTap: ready ? onSend : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ready
                            ? NytoColors.primaryCta
                            : NytoColors.surfaceHighlight,
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 22,
                        color: ready ? Colors.white : NytoColors.muted,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Loading
// ═══════════════════════════════════════════════════════════════════════════

class ChatThreadSkeleton extends StatelessWidget {
  const ChatThreadSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const rows = [
      (false, 180.0, 40.0),
      (false, 120.0, 40.0),
      (true, 200.0, 40.0),
      (false, 230.0, 58.0),
      (true, 140.0, 40.0),
      (true, 90.0, 40.0),
    ];
    return Semantics(
      label: 'Loading messages',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        reverse: true,
        padding: const EdgeInsets.all(NytoSpace.md),
        children: [
          for (final (me, w, h) in rows.reversed)
            Padding(
              padding: const EdgeInsets.only(top: NytoSpace.sm),
              child: Align(
                alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                child: NytoSkeleton(width: w, height: h, radius: 20),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Safety: confirm, actions sheet, report
// ═══════════════════════════════════════════════════════════════════════════

Future<bool> confirmChatAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: NytoText.title3),
      content: Text(message, style: NytoText.callout),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(
          children: [
            Expanded(
              child: NytoButton.secondary(
                label: 'Cancel',
                size: NytoButtonSize.medium,
                onPressed: () => Navigator.pop(ctx, false),
              ),
            ),
            const SizedBox(width: NytoSpace.xs),
            Expanded(
              child: destructive
                  ? NytoButton.destructive(
                      label: confirmLabel,
                      size: NytoButtonSize.medium,
                      onPressed: () => Navigator.pop(ctx, true),
                    )
                  : NytoButton(
                      label: confirmLabel,
                      size: NytoButtonSize.medium,
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
            ),
          ],
        ),
      ],
    ),
  );
  return ok == true;
}

class ChatSheetAction {
  const ChatSheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final bool destructive;
  final VoidCallback onTap;
}

Future<void> showChatActions(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? leading,
  required List<ChatSheetAction> actions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          NytoSpace.gutter,
          0,
          NytoSpace.gutter,
          NytoSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leading != null) ...[
                  leading,
                  const SizedBox(width: NytoSpace.sm),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: NytoText.title3),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle, style: NytoText.footnote),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: NytoSpace.md),
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const NytoDivider(indent: 52),
              _SheetRow(
                action: actions[i],
                onTap: () {
                  Navigator.pop(ctx);
                  actions[i].onTap();
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({required this.action, required this.onTap});

  final ChatSheetAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = action.destructive ? NytoColors.danger : NytoColors.headline;
    return Semantics(
      button: true,
      label: action.label,
      excludeSemantics: true,
      child: NytoPressable(
        onTap: onTap,
        scale: 0.99,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                NytoIconTile(
                  icon: action.icon,
                  size: 40,
                  color: action.destructive ? NytoColors.danger : null,
                ),
                const SizedBox(width: NytoSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.label,
                        style: NytoText.bodyStrong.copyWith(color: color),
                      ),
                      if (action.detail != null) ...[
                        const SizedBox(height: 2),
                        Text(action.detail!, style: NytoText.caption),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Blocks [userId] after a confirm. Returns true when blocked.
Future<bool> blockChatUser(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final ok = await confirmChatAction(
    context,
    title: 'Block $name?',
    message:
        'They won’t be able to message you, and private chats between you '
        'close. They aren’t told you blocked them.',
    confirmLabel: 'Block',
  );
  if (!ok || !context.mounted) return false;
  try {
    await chatApi.blockUser(userId);
    if (context.mounted) showNytoToast(context, '$name is blocked');
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showNytoToast(context, e.message, error: true);
  } catch (_) {
    if (context.mounted) {
      showNytoToast(context, 'Couldn’t block right now. Try again.', error: true);
    }
  }
  return false;
}

/// Report sheet → creates a support ticket for the NYTO team.
Future<void> reportChatUser(
  BuildContext context, {
  required String userId,
  required String name,
  required String where,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportSheet(userId: userId, name: name, where: where),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.userId,
    required this.name,
    required this.where,
  });

  final String userId;
  final String name;
  final String where;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  static const _reasons = [
    'Made me uncomfortable',
    'Harassment or hate',
    'Inappropriate messages',
    'Spam or scam',
    'Something else',
  ];

  final _details = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final details = _details.text.trim();
    try {
      await supportApi.createTicket(
        subject: 'Report: ${widget.name}',
        category: 'OTHER',
        message: [
          'Reason: $reason',
          if (details.isNotEmpty) 'Details: $details',
          'Reported user: ${widget.name} (${widget.userId})',
          'Where: ${widget.where}',
        ].join('\n'),
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context);
      messenger?.hideCurrentSnackBar();
      if (messenger != null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Report sent. Our team reviews every one.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Couldn’t send the report. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            NytoSpace.gutter,
            0,
            NytoSpace.gutter,
            NytoSpace.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Report ${widget.name}', style: NytoText.title3),
              const SizedBox(height: NytoSpace.xxs),
              Text(
                'Tell us what happened. Reports go to the NYTO team, '
                'not to ${widget.name}.',
                style: NytoText.callout,
              ),
              const SizedBox(height: NytoSpace.lg),
              Wrap(
                spacing: NytoSpace.xs,
                runSpacing: NytoSpace.xs,
                children: [
                  for (final r in _reasons)
                    NytoChip(
                      label: r,
                      selected: _reason == r,
                      onTap: () => setState(() => _reason = r),
                    ),
                ],
              ),
              const SizedBox(height: NytoSpace.md),
              TextField(
                controller: _details,
                minLines: 3,
                maxLines: 5,
                maxLength: 1500,
                textCapitalization: TextCapitalization.sentences,
                style: NytoText.body,
                decoration: const InputDecoration(
                  hintText: 'Anything else we should know (optional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: NytoSpace.sm),
                NytoErrorBanner(message: _error!),
              ],
              const SizedBox(height: NytoSpace.md),
              NytoButton(
                label: 'Send report',
                loading: _sending,
                onPressed: _reason == null ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
