import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';

/// Data access for Chats. Screens depend on this, never on raw JSON.
class ChatsRepository {
  const ChatsRepository(this._api);

  final ApiClient _api;

  static const _timeout = Duration(seconds: 12);

  String _group(GroupRef ref) => '/chats/groups/${ref.kind.key}/${Uri.encodeComponent(ref.id)}';

  // ── Groups ──────────────────────────────────────────────────────────────

  Future<List<GroupSummary>> groups() async {
    final json = await _api.get('/chats/groups', auth: true).timeout(_timeout);
    final rows = json['groups'];
    if (rows is! List) return const [];
    return rows.whereType<Map>().map((r) => GroupSummary.fromJson(r.cast<String, dynamic>())).toList();
  }

  Future<GroupDetail> group(GroupRef ref) async {
    final json = await _api.get(_group(ref), auth: true).timeout(_timeout);
    return GroupDetail.fromJson((json['group'] as Map).cast<String, dynamic>());
  }

  Future<MessagePage> groupMessages(GroupRef ref, {String? before, int limit = 50}) async {
    final json = await _api
        .get('${_group(ref)}/messages', auth: true, query: {'limit': '$limit', if (before != null) 'cursor': before})
        .timeout(_timeout);
    return MessagePage.fromJson(json);
  }

  Future<ChatMessage> sendGroup(GroupRef ref, {required String body, required String clientId}) async {
    final json = await _api
        .post('${_group(ref)}/messages', auth: true, body: {'body': body, 'clientMessageId': clientId})
        .timeout(_timeout);
    return ChatMessage.fromJson((json['message'] as Map).cast<String, dynamic>());
  }

  /// Best effort: a missed read mark only leaves a badge up a little longer.
  Future<void> markGroupRead(GroupRef ref, {DateTime? at}) async {
    try {
      await _api.post('${_group(ref)}/read', auth: true, body: {if (at != null) 'at': at.toUtc().toIso8601String()}).timeout(_timeout);
    } catch (_) {}
  }

  // ── Private ─────────────────────────────────────────────────────────────

  /// Accepted chats and my own hellos ([requests] false), or hellos waiting
  /// on me ([requests] true).
  Future<List<PrivateThread>> threads({required bool requests}) async {
    final json = await _api.get('/chat/direct', auth: true, query: {'inbox': requests ? 'requests' : 'individual'}).timeout(_timeout);
    final rows = json['conversations'];
    if (rows is! List) return const [];
    return rows.whereType<Map>().map((r) => PrivateThread.fromJson(r.cast<String, dynamic>())).toList();
  }

  Future<PrivateThread> thread(String threadId) async {
    final json = await _api.get('/chat/direct/${Uri.encodeComponent(threadId)}', auth: true).timeout(_timeout);
    return PrivateThread.fromJson((json['conversation'] as Map).cast<String, dynamic>());
  }

  /// Says hi from [origin]. Returns where things stand afterwards.
  Future<({HiState hi, PrivateThread thread})> sayHi({required String userId, required GroupRef origin, String? note}) async {
    final json = await _api
        .post(
          '/chat/direct/open',
          auth: true,
          body: {
            'userId': userId,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            'origin': {'kind': origin.kind.key.toUpperCase(), 'id': origin.id},
          },
        )
        .timeout(_timeout);
    return (hi: HiState.parse(json['hi']), thread: PrivateThread.fromJson((json['conversation'] as Map).cast<String, dynamic>()));
  }

  Future<void> accept(String threadId) => _api.post('/chat/direct/${Uri.encodeComponent(threadId)}/accept', auth: true).timeout(_timeout);

  Future<void> ignore(String threadId) => _api.post('/chat/direct/${Uri.encodeComponent(threadId)}/decline', auth: true).timeout(_timeout);

  Future<void> block(String userId) => _api.post('/chat/direct/${Uri.encodeComponent(userId)}/block', auth: true).timeout(_timeout);

  Future<MessagePage> threadMessages(String threadId, {String? before, int limit = 50}) async {
    final json = await _api
        .get(
          '/chat/direct/${Uri.encodeComponent(threadId)}/messages',
          auth: true,
          query: {'limit': '$limit', if (before != null) 'cursor': before},
        )
        .timeout(_timeout);
    return MessagePage.fromJson(json);
  }

  Future<ChatMessage> sendPrivate(String threadId, {required String body, required String clientId}) async {
    final json = await _api
        .post('/chat/direct/${Uri.encodeComponent(threadId)}/messages', auth: true, body: {'body': body, 'clientMessageId': clientId})
        .timeout(_timeout);
    return ChatMessage.fromJson((json['message'] as Map).cast<String, dynamic>());
  }

  Future<void> markThreadRead(String threadId, {DateTime? at}) async {
    try {
      await _api
          .post(
            '/chat/direct/${Uri.encodeComponent(threadId)}/read',
            auth: true,
            body: {if (at != null) 'at': at.toUtc().toIso8601String()},
          )
          .timeout(_timeout);
    } catch (_) {}
  }
}

final chatsRepository = ChatsRepository(apiClient);
