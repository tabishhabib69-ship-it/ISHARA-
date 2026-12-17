import 'package:cloud_firestore/cloud_firestore.dart';

import 'models.dart';
import 'social_repository.dart';

/// One-to-one conversations and messages. Security rules make sure only the
/// two participants can read a conversation and only accepted, non-blocked
/// connections can write to it.
class ChatRepository {
  ChatRepository._();
  static final ChatRepository instance = ChatRepository._();

  static const maxMessageLength = 4000;

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _social = SocialRepository.instance;

  CollectionReference<Map<String, dynamic>> get _convs =>
      _db.collection('conversations');

  CollectionReference<Map<String, dynamic>> _messages(String convId) =>
      _convs.doc(convId).collection('messages');

  String get _me => _social.myUid;

  Stream<List<Conversation>> watchMyConversations() {
    final me = _me;
    return _convs.where('participants', arrayContains: me).snapshots().map(
      (s) {
        final list = s.docs.map(Conversation.fromDoc).toList();
        list.sort((a, b) => (b.updatedAt ?? DateTime(2000))
            .compareTo(a.updatedAt ?? DateTime(2000)));
        return list;
      },
    );
  }

  Stream<Conversation?> watchConversation(String convId) => _convs
      .doc(convId)
      .snapshots()
      .map((d) => d.exists ? Conversation.fromDoc(d) : null);

  /// Open (or create) the conversation with an accepted connection.
  Future<String> ensureConversation(String other) async {
    final me = _me;
    if (other == me) {
      throw const SocialException("You can't message yourself.");
    }
    if (!await _social.areConnected(other)) {
      throw const SocialException(
          'You can only message people you are connected with.');
    }
    if (await _social.isBlockedEitherWay(other)) {
      throw const SocialException('You can no longer message this user.');
    }
    final id = pairId(me, other);
    final ref = _convs.doc(id);
    final existing = await ref.get();
    if (existing.exists) return id;
    final ids = [me, other]..sort();
    try {
      await ref.set({
        'participants': ids,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': null,
        'unread': {ids[0]: 0, ids[1]: 0},
        'typing': <String, dynamic>{},
        'readAt': <String, dynamic>{},
        'deliveredAt': <String, dynamic>{},
        'clearedAt': <String, dynamic>{},
      });
    } on FirebaseException catch (e) {
      // The other person created it at the same moment — that's fine.
      if (e.code != 'permission-denied' || !(await ref.get()).exists) rethrow;
    }
    return id;
  }

  /// Latest [limit] messages, newest first.
  Stream<List<ChatMessage>> watchMessages(String convId, {int limit = 50}) =>
      _messages(convId)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots(includeMetadataChanges: true)
          .map((s) => s.docs.map(ChatMessage.fromDoc).toList());

  Future<void> sendMessage({
    required String convId,
    required String other,
    required String text,
    String source = 'text',
    ReplyRef? replyTo,
    Map<String, dynamic>? extra,
  }) async {
    final me = _me;
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (clean.length > maxMessageLength) {
      throw const SocialException('Message is too long.');
    }
    final msgRef = _messages(convId).doc();
    final batch = _db.batch();
    batch.set(msgRef, {
      'senderId': me,
      'text': clean,
      'createdAt': FieldValue.serverTimestamp(),
      'source': source,
      'replyTo': replyTo?.toMap(),
      'deleted': false,
      'deletedFor': <String>[],
      if (extra != null) ...extra,
    });
    batch.update(_convs.doc(convId), {
      'lastMessage': {
        'text': clean.length > 200 ? '${clean.substring(0, 200)}…' : clean,
        'senderId': me,
        'createdAt': FieldValue.serverTimestamp(),
        'source': source,
        'deleted': false,
        'messageId': msgRef.id,
      },
      'updatedAt': FieldValue.serverTimestamp(),
      'unread.$other': FieldValue.increment(1),
      'typing.$me': FieldValue.delete(),
    });
    // Offline, Firestore queues this write and the future completes only when
    // the server confirms it, so the UI must not wait on it: the message
    // shows a clock icon until then.
    await batch.commit();
  }

  /// Send a recorded sign (hand movement) as a message. [clip] is the string
  /// from SignClip.encode(); it travels inside the message document, so no
  /// file storage is needed.
  Future<void> sendSignClip({
    required String convId,
    required String other,
    required String clip,
    ReplyRef? replyTo,
  }) =>
      sendMessage(
        convId: convId,
        other: other,
        text: '✋ Sign message',
        source: 'sign',
        replyTo: replyTo,
        extra: {'signClip': clip},
      );

  /// I opened the chat: everything from the other person is now read.
  Future<void> markRead(String convId) => _convs.doc(convId).update({
        'unread.$_me': 0,
        'readAt.$_me': FieldValue.serverTimestamp(),
        'deliveredAt.$_me': FieldValue.serverTimestamp(),
      });

  /// My device received the conversation update (app is running).
  Future<void> markDelivered(String convId) => _convs
      .doc(convId)
      .update({'deliveredAt.$_me': FieldValue.serverTimestamp()});

  Future<void> setTyping(String convId, bool typing) =>
      _convs.doc(convId).update({
        'typing.$_me': typing ? FieldValue.serverTimestamp() : FieldValue.delete(),
      });

  /// Hide every message up to now, only for me.
  Future<void> clearChat(String convId) => _convs.doc(convId).update({
        'clearedAt.$_me': FieldValue.serverTimestamp(),
        'unread.$_me': 0,
      });

  Future<void> deleteForMe(String convId, String messageId) =>
      _messages(convId).doc(messageId).update({
        'deletedFor': FieldValue.arrayUnion([_me]),
      });

  /// Sender-only: replace the message with "This message was deleted".
  Future<void> deleteForEveryone(
      Conversation conv, ChatMessage message) async {
    if (message.senderId != _me) {
      throw const SocialException('You can only unsend your own messages.');
    }
    await _messages(conv.id).doc(message.id).update({
      'deleted': true,
      'text': '',
      'replyTo': null,
      if (message.signClip != null) 'signClip': FieldValue.delete(),
    });
    if (conv.lastMessage?.messageId == message.id) {
      try {
        await _convs.doc(conv.id).update({
          'lastMessage.text': '',
          'lastMessage.deleted': true,
        });
      } catch (_) {/* preview is cosmetic */}
    }
  }
}
