import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/core/api/api_client.dart';
import 'package:nyto_app/features/chats/data/chats_models.dart';
import 'package:nyto_app/features/chats/data/conversation_controller.dart';
import 'package:nyto_app/features/chats/widgets/chat_kit.dart';

Map<String, dynamic> msg(String id, String sender, DateTime at, {String? clientId, String body = 'hi'}) => {
      'id': id,
      'body': body,
      'clientMessageId': clientId,
      'createdAt': at.toUtc().toIso8601String(),
      'sender': {'id': sender, 'firstName': sender.toUpperCase(), 'initial': sender[0].toUpperCase()},
    };

class FakeChannel implements ChatChannel {
  FakeChannel(this.pages);

  /// Pages by cursor: null → newest page.
  final Map<String?, MessagePage> pages;
  final sent = <String>[];
  final reads = <DateTime>[];
  Completer<ChatMessage>? pendingSend;
  Object? sendError;

  @override
  String get roomId => 'room';
  @override
  Future<MessagePage> load({String? before}) async => pages[before]!;
  @override
  Future<ChatMessage> send({required String body, required String clientId}) async {
    sent.add(clientId);
    if (sendError != null) throw sendError!;
    pendingSend = Completer();
    return pendingSend!.future;
  }

  @override
  Future<void> markRead(DateTime at) async => reads.add(at);
  @override
  void join() {}
  @override
  void leave() {}
}

void main() {
  final t0 = DateTime(2026, 12, 12, 19, 0);

  group('models', () {
    test('group summary parses and survives junk', () {
      final g = GroupSummary.fromJson({
        'kind': 'MEETUP',
        'id': 'm1',
        'title': 'Padel night',
        'category': 'sports',
        'startsAt': t0.toUtc().toIso8601String(),
        'memberCount': 5,
        'capacity': 8,
        'chat': {'state': 'GRACE_PERIOD'},
        'lastMessage': {'body': ' See you! ', 'createdAt': t0.toUtc().toIso8601String(), 'senderName': 'Ben', 'mine': false},
        'unreadCount': 3,
      });
      expect(g.ref, const GroupRef(GroupKind.meetup, 'm1'));
      expect(g.window.canSend, isTrue);
      expect(g.lastMessage!.preview, 'Ben: See you!');
      expect(g.read().unreadCount, 0);

      final junk = GroupSummary.fromJson({'memberCount': 'x', 'chat': 7, 'lastMessage': 'nope'});
      expect(junk.window.canSend, isFalse);
      expect(junk.lastMessage, isNull);
      expect(junk.memberCount, 0);
    });

    test('roster chip joins what is known, and nothing else', () {
      RosterMember m(Map<String, dynamic> extra) => RosterMember.fromJson({'id': 'u', 'firstName': 'Asha', ...extra});
      expect(m({'ageRange': 'late 20s', 'energy': 'Extrovert'}).chip, 'late 20s · Extrovert');
      expect(m({'energy': 'Introvert'}).chip, 'Introvert');
      expect(m({}).chip, isNull);
      expect(m({'hi': 'received'}).hi, HiState.received);
      expect(m({'hi': '???'}).hi, HiState.none);
    });

    test('private thread knows who is waiting on whom', () {
      PrivateThread t(String status, bool mine) => PrivateThread.fromJson({
            'threadId': 't',
            'status': status,
            'initiatedByMe': mine,
            'peer': {'id': 'p', 'firstName': 'Ben'},
            'origin': {'kind': 'TABLE', 'id': 'x', 'title': 'Supper Club'},
          });
      expect(t('PENDING', true).awaitingThem, isTrue);
      expect(t('PENDING', false).awaitingMe, isTrue);
      expect(t('ACTIVE', false).awaitingMe, isFalse);
      expect(t('ACTIVE', false).originTitle, 'Supper Club');
    });
  });

  group('ChatClock', () {
    final now = DateTime(2026, 12, 12, 22, 0); // Saturday
    test('stamps', () {
      expect(ChatClock.time(DateTime(2026, 12, 12, 0, 5)), '12:05\u00A0AM');
      expect(ChatClock.time(DateTime(2026, 12, 12, 13, 30)), '1:30\u00A0PM');
      expect(ChatClock.stamp(DateTime(2026, 12, 12, 9, 0), now: now), '9:00\u00A0AM');
      expect(ChatClock.stamp(DateTime(2026, 12, 11, 9, 0), now: now), 'Yesterday');
      expect(ChatClock.stamp(DateTime(2026, 12, 8, 9, 0), now: now), 'Tue');
      expect(ChatClock.stamp(DateTime(2026, 11, 30, 9, 0), now: now), '30 Nov');
      expect(ChatClock.dayLabel(DateTime(2026, 12, 4), now: now), 'Friday, 4 Dec');
    });
  });

  group('ConversationController', () {
    late FakeChannel channel;
    late ConversationController c;

    setUp(() {
      channel = FakeChannel({
        null: MessagePage([
          ChatMessage.fromJson(msg('s2', 'ben', t0.add(const Duration(minutes: 2)))),
          ChatMessage.fromJson(msg('s3', 'me', t0.add(const Duration(minutes: 3)))),
        ], 'cur'),
        'cur': MessagePage([ChatMessage.fromJson(msg('s1', 'ben', t0))], null),
      });
      c = ConversationController(channel: channel, myId: 'me');
    });

    tearDown(() => c.dispose());

    test('loads newest, then older pages, without duplicates', () async {
      await c.refresh();
      expect(c.messages.map((m) => m.id), ['s2', 's3']);
      expect(c.hasMore, isTrue);
      expect(c.isMine(c.messages.last), isTrue);
      await c.loadOlder();
      await c.loadOlder(); // no cursor left: a no-op
      expect(c.messages.map((m) => m.id), ['s1', 's2', 's3']);
      expect(c.hasMore, isFalse);
    });

    test('an optimistic send is swapped for the saved message', () async {
      await c.refresh();
      unawaited(c.send('  hello  '));
      await Future<void>.delayed(Duration.zero);
      expect(c.messages.last.state, SendState.sending);
      expect(c.messages.last.body, 'hello');
      final clientId = channel.sent.single;

      channel.pendingSend!.complete(ChatMessage.fromJson(
        msg('s4', 'me', t0.add(const Duration(minutes: 4)), clientId: clientId, body: 'hello'),
      ));
      await Future<void>.delayed(Duration.zero);
      expect(c.messages.last.id, 's4');
      expect(c.messages.last.state, SendState.sent);
      expect(c.messages.where((m) => m.body == 'hello'), hasLength(1));
    });

    test('a failed send can be retried with the same client id', () async {
      await c.refresh();
      channel.sendError = ApiException('This chat has closed.', statusCode: 403);
      await c.send('late reply');
      expect(c.messages.last.state, SendState.failed);
      expect(c.takeSendError(), 'This chat has closed.');
      expect(c.takeSendError(), isNull, reason: 'shown once');

      channel.sendError = null;
      unawaited(c.send('', retry: c.messages.last));
      await Future<void>.delayed(Duration.zero);
      expect(channel.sent, hasLength(2));
      expect(channel.sent[0], channel.sent[1]);
      expect(c.messages.last.state, SendState.sending);
    });

    test('discard drops only the failed copy', () async {
      await c.refresh();
      channel.sendError = Exception('offline');
      await c.send('oops');
      c.discard(c.messages.last);
      expect(c.messages.map((m) => m.id), ['s2', 's3']);
    });
  });
  test('people count includes friends booked on a Duo or Squad', () {
    final d = GroupDetail.fromJson({
      'summary': {'kind': 'MEETUP', 'id': 'm1', 'title': 'Board games'},
      'roster': [
        {'id': 'h', 'firstName': 'Sai', 'isHost': true},
        {'id': 'u', 'firstName': 'Meera', 'isYou': true, 'guests': 1},
      ],
    });
    expect(d.peopleCount, 3);
    expect(d.summary.memberCount, 3);
  });
}
