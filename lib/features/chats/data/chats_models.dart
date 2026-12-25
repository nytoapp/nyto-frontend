import 'package:flutter/foundation.dart';
import 'package:nyto_app/core/theme/ds_tokens.dart';

/// Chats data, parsed once at the edge. Screens never read raw JSON.
///
/// Every parser is forgiving: a missing or malformed field falls back to a
/// safe default instead of throwing, so one odd row never blanks the list.

String _str(Object? v, [String fallback = '']) => v is String ? v : (v == null ? fallback : '$v');
int _int(Object? v, [int fallback = 0]) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? fallback);
bool _bool(Object? v) => v == true;
DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];

// ── Group chats ────────────────────────────────────────────────────────────

enum GroupKind {
  table,
  meetup;

  static GroupKind parse(Object? v) => _str(v).toUpperCase() == 'MEETUP' ? meetup : table;

  /// Path segment and socket room prefix.
  String get key => name;
}

@immutable
class GroupRef {
  const GroupRef(this.kind, this.id);
  final GroupKind kind;
  final String id;

  @override
  bool operator ==(Object other) => other is GroupRef && other.kind == kind && other.id == id;
  @override
  int get hashCode => Object.hash(kind, id);
}

/// Whether a group chat still takes messages.
enum ChatWindowState {
  active,
  grace,
  closed;

  static ChatWindowState parse(Object? v) => switch (_str(v)) {
    'ACTIVE' => active,
    'GRACE_PERIOD' => grace,
    _ => closed,
  };
}

@immutable
class ChatWindow {
  const ChatWindow({required this.state, this.closesAt, this.cancelled = false});
  final ChatWindowState state;

  /// The plan was called off, rather than the chat having run its course.
  final bool cancelled;
  final DateTime? closesAt;

  bool get canSend => state != ChatWindowState.closed;

  factory ChatWindow.fromJson(Map<String, dynamic> j) =>
      ChatWindow(state: ChatWindowState.parse(j['state']), closesAt: _time(j['chatClosesAt']), cancelled: j['cancelled'] == true);
}

@immutable
class LastMessage {
  const LastMessage({required this.body, required this.at, required this.senderName, required this.mine});
  final String body;
  final DateTime at;
  final String senderName;
  final bool mine;

  static LastMessage? fromJson(Object? raw) {
    final j = _map(raw);
    final at = _time(j['createdAt']);
    if (j.isEmpty || at == null) return null;
    return LastMessage(body: _str(j['body']).trim(), at: at, senderName: _str(j['senderName'], 'Someone'), mine: _bool(j['mine']));
  }

  /// "You: …" / "Priya: …" preview line.
  String get preview => '${mine ? 'You' : senderName}: $body';
}

@immutable
class GroupSummary {
  const GroupSummary({
    required this.ref,
    required this.title,
    required this.category,
    required this.coverImageUrl,
    required this.place,
    required this.startsAt,
    required this.memberCount,
    required this.capacity,
    required this.window,
    required this.lastMessage,
    required this.unreadCount,
  });

  final GroupRef ref;
  final String title;
  final DsCategory category;
  final String? coverImageUrl;
  final String place;
  final DateTime startsAt;
  final int memberCount;
  final int capacity;
  final ChatWindow window;
  final LastMessage? lastMessage;
  final int unreadCount;

  factory GroupSummary.fromJson(Map<String, dynamic> j) => GroupSummary(
    ref: GroupRef(GroupKind.parse(j['kind']), _str(j['id'])),
    title: _str(j['title'], 'Your plan'),
    category: DsCategory.parse(_str(j['category'])),
    coverImageUrl: j['coverImageUrl'] as String?,
    place: _str(j['place']),
    startsAt: _time(j['startsAt']) ?? DateTime.now(),
    memberCount: _int(j['memberCount']),
    capacity: _int(j['capacity'], 6),
    window: ChatWindow.fromJson(_map(j['chat'])),
    lastMessage: LastMessage.fromJson(j['lastMessage']),
    unreadCount: _int(j['unreadCount']),
  );

  GroupSummary read() => unreadCount == 0
      ? this
      : GroupSummary(
          ref: ref,
          title: title,
          category: category,
          coverImageUrl: coverImageUrl,
          place: place,
          startsAt: startsAt,
          memberCount: memberCount,
          capacity: capacity,
          window: window,
          lastMessage: lastMessage,
          unreadCount: 0,
        );
}

// ── Who's going ────────────────────────────────────────────────────────────

/// Where a private hello stands, seen from my side.
enum HiState {
  none,
  sent,
  received,
  connected;

  static HiState parse(Object? v) => switch (_str(v)) {
    'sent' => sent,
    'received' => received,
    'connected' => connected,
    _ => none,
  };
}

@immutable
class RosterMember {
  const RosterMember({
    required this.id,
    required this.firstName,
    required this.initial,
    required this.verified,
    required this.energy,
    required this.oneLiner,
    required this.ageRange,
    required this.isYou,
    required this.isHost,
    required this.guests,
    required this.hi,
    required this.threadId,
    this.interests = const [],
    this.from,
    this.kmAway,
  });

  final String id;
  final String firstName;
  final String initial;
  final bool verified;
  final String? energy;
  final String? oneLiner;
  final String? ageRange;
  final bool isYou;
  final bool isHost;
  final int guests;
  final HiState hi;
  final String? threadId;

  /// Interest catalogue ids, so guests can spot what they share.
  final List<String> interests;

  /// The area they call home, never an exact location.
  final String? from;

  /// Rough km from their area to the plan's area.
  final int? kmAway;

  /// "From Madhapur · 3 km away", "From Madhapur · same area", or null.
  String? get fromLine {
    final f = from;
    if (f == null) return null;
    final km = kmAway;
    if (km == null) return 'From $f';
    return km == 0 ? 'From $f · same area' : 'From $f · $km km away';
  }

  /// "late 20s · Extrovert", or whichever half is known.
  String? get chip {
    final parts = [ageRange, energy].whereType<String>().toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }

  factory RosterMember.fromJson(Map<String, dynamic> j) {
    final name = _str(j['firstName'], 'Guest');
    return RosterMember(
      id: _str(j['id']),
      firstName: name,
      initial: _str(j['initial'], name.isEmpty ? '?' : name[0].toUpperCase()),
      verified: _bool(j['verified']),
      energy: j['energy'] as String?,
      oneLiner: j['oneLiner'] as String?,
      ageRange: j['ageRange'] as String?,
      isYou: _bool(j['isYou']),
      isHost: _bool(j['isHost']),
      guests: _int(j['guests']),
      hi: HiState.parse(j['hi']),
      threadId: j['threadId'] as String?,
      interests: j['interests'] is List ? (j['interests'] as List).whereType<String>().toList() : const [],
      from: j['from'] as String?,
      kmAway: j['kmAway'] is num ? (j['kmAway'] as num).toInt() : null,
    );
  }

  RosterMember withHi(HiState hi, {String? threadId}) => RosterMember(
    id: id,
    firstName: firstName,
    initial: initial,
    verified: verified,
    energy: energy,
    oneLiner: oneLiner,
    ageRange: ageRange,
    isYou: isYou,
    isHost: isHost,
    guests: guests,
    hi: hi,
    threadId: threadId ?? this.threadId,
    interests: interests,
    from: from,
    kmAway: kmAway,
  );
}

@immutable
class EntryPass {
  const EntryPass({required this.code, required this.seats, required this.checkedIn});
  final String code;
  final int seats;
  final bool checkedIn;

  static EntryPass? fromJson(Object? raw) {
    final j = _map(raw);
    final code = _str(j['code']);
    if (code.isEmpty) return null;
    return EntryPass(code: code, seats: _int(j['seats'], 1), checkedIn: _bool(j['checkedIn']));
  }
}

@immutable
class GroupMatch {
  const GroupMatch({required this.line, required this.interests});
  final String line;
  final List<String> interests;

  static GroupMatch? fromJson(Object? raw) {
    final j = _map(raw);
    final line = _str(j['line']);
    if (line.isEmpty) return null;
    return GroupMatch(line: line, interests: _list(j['interests']).map((i) => _str(i['label'])).where((s) => s.isNotEmpty).toList());
  }
}

@immutable
class GroupDetail {
  const GroupDetail({
    required this.summary,
    required this.pass,
    required this.roster,
    required this.openSpots,
    required this.isPrivate,
    required this.icebreaker,
    required this.match,
  });

  /// Header facts. [GroupSummary.lastMessage] and unread are not sent here.
  final GroupSummary summary;
  final EntryPass? pass;
  final List<RosterMember> roster;
  final int openSpots;
  final bool isPrivate;
  final String icebreaker;
  final GroupMatch? match;

  RosterMember? get me => roster.where((m) => m.isYou).firstOrNull;

  /// People going, friends on a Duo or Squad booking included.
  int get peopleCount => roster.fold<int>(0, (n, m) => n + 1 + m.guests);

  factory GroupDetail.fromJson(Map<String, dynamic> j) {
    final s = _map(j['summary']);
    final roster = _list(j['roster']).map(RosterMember.fromJson).toList();
    return GroupDetail(
      summary: GroupSummary.fromJson({...s, 'memberCount': roster.fold<int>(0, (n, m) => n + 1 + m.guests), 'unreadCount': 0}),
      pass: EntryPass.fromJson(j['pass']),
      roster: roster,
      openSpots: _int(j['openSpots']),
      isPrivate: _bool(j['isPrivate']),
      icebreaker: _str(j['icebreaker']),
      match: GroupMatch.fromJson(j['match']),
    );
  }

  GroupDetail withMember(RosterMember updated) => GroupDetail(
    summary: summary,
    pass: pass,
    roster: [for (final m in roster) m.id == updated.id ? updated : m],
    openSpots: openSpots,
    isPrivate: isPrivate,
    icebreaker: icebreaker,
    match: match,
  );
}

// ── Messages ───────────────────────────────────────────────────────────────

enum SendState { sending, sent, failed }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.body,
    required this.at,
    required this.senderId,
    required this.senderName,
    required this.senderInitial,
    this.clientId,
    this.state = SendState.sent,
  });

  /// Server id, or the client id while the message is still in flight.
  final String id;
  final String body;
  final DateTime at;
  final String senderId;
  final String senderName;
  final String senderInitial;
  final String? clientId;
  final SendState state;

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    final sender = _map(j['sender']);
    final name = _str(sender['firstName'], 'Guest');
    return ChatMessage(
      id: _str(j['id']),
      body: _str(j['body']),
      at: _time(j['createdAt']) ?? DateTime.now(),
      senderId: _str(sender['id']),
      senderName: name,
      senderInitial: _str(sender['initial'], name.isEmpty ? '?' : name[0]),
      clientId: j['clientMessageId'] as String?,
    );
  }

  ChatMessage copyWith({SendState? state}) => ChatMessage(
    id: id,
    body: body,
    at: at,
    senderId: senderId,
    senderName: senderName,
    senderInitial: senderInitial,
    clientId: clientId,
    state: state ?? this.state,
  );
}

@immutable
class MessagePage {
  const MessagePage(this.messages, this.nextCursor);
  final List<ChatMessage> messages;
  final String? nextCursor;

  factory MessagePage.fromJson(Map<String, dynamic> j) =>
      MessagePage(_list(j['messages']).map(ChatMessage.fromJson).toList(), j['nextCursor'] as String?);
}

// ── Private chats ──────────────────────────────────────────────────────────

enum ThreadStatus {
  pending,
  active,
  declined;

  static ThreadStatus parse(Object? v) => switch (_str(v)) {
    'ACTIVE' => active,
    'DECLINED' => declined,
    _ => pending,
  };
}

@immutable
class PrivateThread {
  const PrivateThread({
    required this.id,
    required this.status,
    required this.initiatedByMe,
    required this.peerId,
    required this.peerName,
    required this.peerInitial,
    required this.originTitle,
    required this.lastMessage,
    required this.unreadCount,
    required this.updatedAt,
  });

  final String id;
  final ThreadStatus status;
  final bool initiatedByMe;
  final String peerId;
  final String peerName;
  final String peerInitial;
  final String? originTitle;
  final LastMessage? lastMessage;
  final int unreadCount;
  final DateTime updatedAt;

  /// My hello, waiting on them.
  bool get awaitingThem => status == ThreadStatus.pending && initiatedByMe;

  /// Their hello, waiting on me.
  bool get awaitingMe => status == ThreadStatus.pending && !initiatedByMe;

  /// This thread once I have accepted their hello: the chat is open.
  PrivateThread accepted() => PrivateThread(
    id: id,
    status: ThreadStatus.active,
    initiatedByMe: initiatedByMe,
    peerId: peerId,
    peerName: peerName,
    peerInitial: peerInitial,
    originTitle: originTitle,
    lastMessage: lastMessage,
    unreadCount: unreadCount,
    updatedAt: updatedAt,
  );

  factory PrivateThread.fromJson(Map<String, dynamic> j) {
    final peer = _map(j['peer']);
    final last = _map(j['lastMessage']);
    final name = _str(peer['firstName'], 'Guest');
    final lastAt = _time(last['createdAt']);
    return PrivateThread(
      id: _str(j['threadId']),
      status: ThreadStatus.parse(j['status']),
      initiatedByMe: _bool(j['initiatedByMe']),
      peerId: _str(peer['id']),
      peerName: name,
      peerInitial: _str(peer['initial'], name.isEmpty ? '?' : name[0]),
      originTitle: _map(j['origin'])['title'] as String?,
      lastMessage: lastAt == null
          ? null
          : LastMessage(body: _str(last['body']).trim(), at: lastAt, senderName: _str(last['senderName']), mine: _bool(last['mine'])),
      unreadCount: _int(j['unreadCount']),
      updatedAt: _time(j['updatedAt']) ?? DateTime.now(),
    );
  }
}
