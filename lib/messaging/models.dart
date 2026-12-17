import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore layout of the Conversation & Messaging module (all additive —
/// nothing here touches the existing `users/{uid}` documents' fields except
/// the optional `fcmTokens` array used for message push):
///
///   profiles/{uid}                  public, discoverable profile + presence
///   usernames/{usernameLower}       { uid } — guarantees unique usernames
///   follows/{followerId_followeeId} one-way follow
///   connections/{pairId}            mutual connection (pending → accepted)
///   blocks/{blockerId_blockedId}    block
///   conversations/{pairId}          one-to-one chat + per-user state maps
///   conversations/{pairId}/messages/{id}
///
/// `pairId` = the two uids sorted and joined with "_", so there can only ever
/// be ONE connection and ONE conversation per pair of users.
String pairId(String a, String b) =>
    a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;

Map<String, DateTime?> _tsMap(dynamic v) {
  if (v is! Map) return {};
  return v.map((k, val) => MapEntry(k.toString(), _ts(val)));
}

/// How long a presence heartbeat stays valid. The app refreshes it every
/// minute while in the foreground; a crashed/killed app goes stale.
const presenceTtl = Duration(minutes: 2, seconds: 30);

class SocialProfile {
  final String uid;
  final String name;
  final String username;
  final String bio;
  final String? photoUrl;
  final bool online;
  final DateTime? lastSeen;
  final DateTime? createdAt;

  const SocialProfile({
    required this.uid,
    required this.name,
    required this.username,
    this.bio = '',
    this.photoUrl,
    this.online = false,
    this.lastSeen,
    this.createdAt,
  });

  factory SocialProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ??
        const <String, dynamic>{};
    return SocialProfile(
      uid: d.id,
      name: (m['name'] as String?)?.trim().isNotEmpty == true
          ? (m['name'] as String).trim()
          : 'Ishara user',
      username: (m['username'] as String?) ?? '',
      bio: (m['bio'] as String?) ?? '',
      photoUrl: (m['photoUrl'] as String?)?.isNotEmpty == true
          ? m['photoUrl'] as String
          : null,
      online: m['online'] == true,
      lastSeen: _ts(m['lastSeen']),
      createdAt: _ts(m['createdAt']),
    );
  }

  /// Online only if the flag is set AND the heartbeat is fresh.
  bool get isOnlineNow =>
      online &&
      lastSeen != null &&
      DateTime.now().difference(lastSeen!) < presenceTtl;

  String get initial => name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
}

enum ConnectionStatus { none, outgoing, incoming, connected }

class Connection {
  final String id;
  final List<String> users;
  final String requesterId;
  final String recipientId;
  final String status; // pending | accepted
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const Connection({
    required this.id,
    required this.users,
    required this.requesterId,
    required this.recipientId,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  factory Connection.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ??
        const <String, dynamic>{};
    return Connection(
      id: d.id,
      users: List<String>.from(m['users'] ?? const []),
      requesterId: m['requesterId'] ?? '',
      recipientId: m['recipientId'] ?? '',
      status: m['status'] ?? 'pending',
      createdAt: _ts(m['createdAt']),
      updatedAt: _ts(m['updatedAt']),
    );
  }

  bool get accepted => status == 'accepted';
  String otherOf(String me) =>
      users.firstWhere((u) => u != me, orElse: () => '');

  ConnectionStatus statusFor(String me) {
    if (accepted) return ConnectionStatus.connected;
    return requesterId == me
        ? ConnectionStatus.outgoing
        : ConnectionStatus.incoming;
  }
}

class LastMessage {
  final String text;
  final String senderId;
  final DateTime? createdAt;
  final String source; // text | gesture
  final bool deleted;
  final String? messageId;

  const LastMessage({
    required this.text,
    required this.senderId,
    this.createdAt,
    this.source = 'text',
    this.deleted = false,
    this.messageId,
  });

  static LastMessage? fromMap(dynamic v) {
    if (v is! Map) return null;
    return LastMessage(
      text: (v['text'] as String?) ?? '',
      senderId: (v['senderId'] as String?) ?? '',
      createdAt: _ts(v['createdAt']),
      source: (v['source'] as String?) ?? 'text',
      deleted: v['deleted'] == true,
      messageId: v['messageId'] as String?,
    );
  }
}

class Conversation {
  final String id;
  final List<String> participants;
  final LastMessage? lastMessage;
  final DateTime? updatedAt;
  final Map<String, int> unread;
  final Map<String, DateTime?> typing;
  final Map<String, DateTime?> readAt;
  final Map<String, DateTime?> deliveredAt;
  final Map<String, DateTime?> clearedAt;

  const Conversation({
    required this.id,
    required this.participants,
    this.lastMessage,
    this.updatedAt,
    this.unread = const {},
    this.typing = const {},
    this.readAt = const {},
    this.deliveredAt = const {},
    this.clearedAt = const {},
  });

  factory Conversation.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ??
        const <String, dynamic>{};
    final u = m['unread'];
    return Conversation(
      id: d.id,
      participants: List<String>.from(m['participants'] ?? const []),
      lastMessage: LastMessage.fromMap(m['lastMessage']),
      updatedAt: _ts(m['updatedAt']),
      unread: u is Map
          ? u.map((k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0))
          : const {},
      typing: _tsMap(m['typing']),
      readAt: _tsMap(m['readAt']),
      deliveredAt: _tsMap(m['deliveredAt']),
      clearedAt: _tsMap(m['clearedAt']),
    );
  }

  String otherOf(String me) =>
      participants.firstWhere((u) => u != me, orElse: () => '');

  int unreadFor(String me) => unread[me] ?? 0;

  bool isTyping(String uid) {
    final t = typing[uid];
    return t != null && DateTime.now().difference(t).inSeconds < 6;
  }

  /// The last message is hidden if the user cleared the chat after it.
  bool lastVisibleTo(String me) {
    final lm = lastMessage;
    if (lm == null) return false;
    final c = clearedAt[me];
    return c == null || (lm.createdAt != null && lm.createdAt!.isAfter(c));
  }
}

class ReplyRef {
  final String id;
  final String text;
  final String senderId;
  const ReplyRef({required this.id, required this.text, required this.senderId});

  Map<String, dynamic> toMap() => {'id': id, 'text': text, 'senderId': senderId};

  static ReplyRef? fromMap(dynamic v) {
    if (v is! Map) return null;
    return ReplyRef(
      id: (v['id'] as String?) ?? '',
      text: (v['text'] as String?) ?? '',
      senderId: (v['senderId'] as String?) ?? '',
    );
  }
}

enum Receipt { pending, sent, delivered, read }

class ChatMessage {
  final String id;
  final String senderId;
  final String text;
  final DateTime createdAt;
  final ReplyRef? replyTo;
  final String source; // text | gesture
  final bool deleted;
  final List<String> deletedFor;
  final bool pending; // local write not yet confirmed by the server
  final String? signClip; // encoded hand-movement clip (source == 'sign')

  const ChatMessage({
    this.signClip,
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.replyTo,
    this.source = 'text',
    this.deleted = false,
    this.deletedFor = const [],
    this.pending = false,
  });

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ??
        const <String, dynamic>{};
    return ChatMessage(
      id: d.id,
      senderId: (m['senderId'] as String?) ?? '',
      text: (m['text'] as String?) ?? '',
      createdAt: _ts(m['createdAt']) ?? DateTime.now(),
      replyTo: ReplyRef.fromMap(m['replyTo']),
      source: (m['source'] as String?) ?? 'text',
      deleted: m['deleted'] == true,
      deletedFor: List<String>.from(m['deletedFor'] ?? const []),
      pending: d.metadata.hasPendingWrites,
      signClip: m['signClip'] as String?,
    );
  }

  bool get fromGesture => source == 'gesture';
  bool get isSign => source == 'sign' && signClip != null && !deleted;

  Receipt receiptIn(Conversation c, String other) {
    if (pending) return Receipt.pending;
    final r = c.readAt[other];
    if (r != null && !r.isBefore(createdAt)) return Receipt.read;
    final dl = c.deliveredAt[other];
    if (dl != null && !dl.isBefore(createdAt)) return Receipt.delivered;
    return Receipt.sent;
  }
}
