import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/messaging/models.dart';
import 'package:Signora/messaging/widgets/common.dart';

void main() {
  group('pairId', () {
    test('is the same from both sides', () {
      expect(pairId('bob', 'alice'), 'alice_bob');
      expect(pairId('alice', 'bob'), 'alice_bob');
    });
  });

  group('receipts', () {
    final sentAt = DateTime(2026, 12, 12, 10, 0);
    ChatMessage msg({bool pending = false}) => ChatMessage(
        id: 'm1', senderId: 'alice', text: 'hi', createdAt: sentAt, pending: pending);

    test('pending until the server confirms', () {
      const c = Conversation(id: 'alice_bob', participants: ['alice', 'bob']);
      expect(msg(pending: true).receiptIn(c, 'bob'), Receipt.pending);
      expect(msg().receiptIn(c, 'bob'), Receipt.sent);
    });

    test('delivered then read follow the recipient timestamps', () {
      final delivered = Conversation(
          id: 'alice_bob',
          participants: const ['alice', 'bob'],
          deliveredAt: {'bob': sentAt.add(const Duration(seconds: 1))});
      expect(msg().receiptIn(delivered, 'bob'), Receipt.delivered);

      final read = Conversation(
          id: 'alice_bob',
          participants: const ['alice', 'bob'],
          deliveredAt: {'bob': sentAt.add(const Duration(seconds: 1))},
          readAt: {'bob': sentAt.add(const Duration(seconds: 5))});
      expect(msg().receiptIn(read, 'bob'), Receipt.read);
    });

    test('an older read marker does not mark a newer message read', () {
      final c = Conversation(
          id: 'alice_bob',
          participants: const ['alice', 'bob'],
          readAt: {'bob': sentAt.subtract(const Duration(minutes: 1))});
      expect(msg().receiptIn(c, 'bob'), Receipt.sent);
    });
  });

  group('conversation', () {
    test('otherOf / unreadFor', () {
      const c = Conversation(
          id: 'alice_bob', participants: ['alice', 'bob'], unread: {'bob': 3});
      expect(c.otherOf('alice'), 'bob');
      expect(c.unreadFor('bob'), 3);
      expect(c.unreadFor('alice'), 0);
    });

    test('cleared chat hides the last message until a new one arrives', () {
      final t = DateTime(2026, 12, 12, 9);
      final c = Conversation(
        id: 'alice_bob',
        participants: const ['alice', 'bob'],
        lastMessage: LastMessage(text: 'old', senderId: 'bob', createdAt: t),
        clearedAt: {'alice': t.add(const Duration(minutes: 1))},
      );
      expect(c.lastVisibleTo('alice'), isFalse);
      expect(c.lastVisibleTo('bob'), isTrue);
    });

    test('typing expires after a few seconds', () {
      final c = Conversation(
          id: 'x',
          participants: const ['a', 'b'],
          typing: {
            'a': DateTime.now(),
            'b': DateTime.now().subtract(const Duration(seconds: 30)),
          });
      expect(c.isTyping('a'), isTrue);
      expect(c.isTyping('b'), isFalse);
    });
  });

  group('presence', () {
    test('online needs a fresh heartbeat', () {
      final fresh = SocialProfile(
          uid: 'a', name: 'A', username: 'a', online: true, lastSeen: DateTime.now());
      final stale = SocialProfile(
          uid: 'a',
          name: 'A',
          username: 'a',
          online: true,
          lastSeen: DateTime.now().subtract(const Duration(minutes: 10)));
      expect(fresh.isOnlineNow, isTrue);
      expect(presenceLabel(fresh), 'Online');
      expect(stale.isOnlineNow, isFalse);
      expect(presenceLabel(stale), 'Last seen 10 min ago');
    });
  });

  group('connection status', () {
    test('is relative to the viewer', () {
      const pending = Connection(
          id: 'alice_bob',
          users: ['alice', 'bob'],
          requesterId: 'alice',
          recipientId: 'bob',
          status: 'pending');
      expect(pending.statusFor('alice'), ConnectionStatus.outgoing);
      expect(pending.statusFor('bob'), ConnectionStatus.incoming);
      const accepted = Connection(
          id: 'alice_bob',
          users: ['alice', 'bob'],
          requesterId: 'alice',
          recipientId: 'bob',
          status: 'accepted');
      expect(accepted.statusFor('bob'), ConnectionStatus.connected);
    });
  });
}
