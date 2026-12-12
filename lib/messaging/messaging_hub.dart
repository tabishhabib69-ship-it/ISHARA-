import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../services/notification_service.dart';
import 'chat_repository.dart';
import 'models.dart';
import 'social_repository.dart';

/// App-wide messaging background work while a real (non-guest) user is
/// signed in:
///  * presence — online flag + heartbeat, last seen on background
///  * "delivered" receipts for conversations that changed
///  * unread / pending-request badge counts
///  * local notifications for new messages and connection requests
///  * the device's FCM token (for push when the app is closed)
class MessagingHub with WidgetsBindingObserver {
  MessagingHub._();
  static final MessagingHub instance = MessagingHub._();

  final ValueNotifier<int> unreadTotal = ValueNotifier<int>(0);
  final ValueNotifier<int> incomingRequests = ValueNotifier<int>(0);
  final ValueNotifier<bool> hasProfile = ValueNotifier<bool>(false);

  /// The chat currently on screen (no notification for it).
  String? activeConversationId;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<List<Conversation>>? _convSub;
  StreamSubscription<List<Connection>>? _connSub;
  StreamSubscription<SocialProfile?>? _profileSub;
  Timer? _heartbeat;
  String? _uid;
  bool _observing = false;
  bool _foreground = true;

  final Map<String, String?> _lastMessageIds = {};
  // Message id last marked delivered per conversation (a pending server
  // timestamp reads back as null, so without this we'd write repeatedly).
  final Map<String, String?> _deliveredFor = {};
  final Set<String> _knownIncoming = {};
  bool _convPrimed = false;
  bool _connPrimed = false;
  final Map<String, String> _nameCache = {};

  void init() {
    _authSub ??= FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }

  void _onAuth(User? user) {
    final uid = (user == null || user.isAnonymous) ? null : user.uid;
    if (uid == _uid) return;
    _stop(markOffline: _uid != null);
    _uid = uid;
    if (uid != null) _start(uid);
  }

  void _start(String uid) {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _profileSub = SocialRepository.instance.watchProfile(uid).listen((p) {
      final had = hasProfile.value;
      hasProfile.value = p != null;
      if (p != null && !had) {
        _setOnline(true);
        _startListeners(uid);
      }
    }, onError: (_) {});
    _saveFcmToken(uid);
  }

  void _startListeners(String uid) {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_foreground) _setOnline(true);
    });
    _convSub?.cancel();
    _convSub = ChatRepository.instance
        .watchMyConversations()
        .listen((list) => _onConversations(uid, list), onError: (_) {});
    _connSub?.cancel();
    _connSub = SocialRepository.instance
        .watchMyConnections()
        .listen((list) => _onConnections(uid, list), onError: (_) {});
  }

  void _stop({bool markOffline = false}) {
    if (markOffline) _setOnline(false);
    _heartbeat?.cancel();
    _heartbeat = null;
    _convSub?.cancel();
    _convSub = null;
    _connSub?.cancel();
    _connSub = null;
    _profileSub?.cancel();
    _profileSub = null;
    _lastMessageIds.clear();
    _deliveredFor.clear();
    _knownIncoming.clear();
    _convPrimed = false;
    _connPrimed = false;
    unreadTotal.value = 0;
    incomingRequests.value = 0;
    hasProfile.value = false;
    activeConversationId = null;
  }

  /// Call before signing out so the profile shows "last seen" right away.
  Future<void> goOffline() => _setOnline(false);

  Future<void> _setOnline(bool online) async {
    final uid = _uid;
    if (uid == null || !hasProfile.value) return;
    try {
      await FirebaseFirestore.instance.collection('profiles').doc(uid).update({
        'online': online,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (_) {/* offline or no profile — ignore */}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    _setOnline(fg);
  }

  Future<String> _nameOf(String uid) async {
    final cached = _nameCache[uid];
    if (cached != null) return cached;
    try {
      final p = await SocialRepository.instance.getProfile(uid);
      final n = p?.name ?? 'Ishara user';
      _nameCache[uid] = n;
      return n;
    } catch (_) {
      return 'Ishara user';
    }
  }

  void _onConversations(String me, List<Conversation> list) {
    var total = 0;
    for (final c in list) {
      total += c.unreadFor(me);
      final lm = c.lastMessage;
      final prevId = _lastMessageIds[c.id];
      _lastMessageIds[c.id] = lm?.messageId;
      if (lm == null || lm.senderId == me || lm.deleted) continue;

      // Delivered receipt: my device has now seen this message.
      final delivered = c.deliveredAt[me];
      if (lm.createdAt != null &&
          _deliveredFor[c.id] != lm.messageId &&
          (delivered == null || delivered.isBefore(lm.createdAt!))) {
        _deliveredFor[c.id] = lm.messageId;
        ChatRepository.instance.markDelivered(c.id).catchError((_) {});
      }

      final isNew = _convPrimed && lm.messageId != prevId;
      if (isNew && c.id != activeConversationId && c.unreadFor(me) > 0) {
        _nameOf(lm.senderId).then((name) => NotificationService.instance
            .showMessage(
                name,
                lm.source == 'gesture'
                    ? '✋ ${lm.text}'
                    : lm.text));
      }
    }
    _convPrimed = true;
    unreadTotal.value = total;
  }

  void _onConnections(String me, List<Connection> list) {
    final incoming = list
        .where((c) => !c.accepted && c.recipientId == me)
        .toList();
    incomingRequests.value = incoming.length;
    for (final c in incoming) {
      if (_knownIncoming.add(c.id) && _connPrimed) {
        _nameOf(c.requesterId).then((name) => NotificationService.instance
            .showMessage('New connection request',
                '$name wants to connect with you on Ishara'));
      }
    }
    _knownIncoming.retainWhere((id) => incoming.any((c) => c.id == id));
    _connPrimed = true;
  }

  /// Stored in the private users/{uid} doc (owner-only) so a Cloud Function
  /// can push new messages while the app is closed.
  Future<void> _saveFcmToken(String uid) async {
    if (kIsWeb) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
      }, SetOptions(merge: true));
    } catch (_) {/* push is best-effort */}
  }
}
