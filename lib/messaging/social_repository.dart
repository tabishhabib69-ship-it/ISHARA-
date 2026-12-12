import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';

/// Thrown for user-facing failures (shown as-is in a snackbar).
class SocialException implements Exception {
  final String message;
  const SocialException(this.message);
  @override
  String toString() => message;
}

/// Discovery, follows, connection requests and blocking.
class SocialRepository {
  SocialRepository._();
  static final SocialRepository instance = SocialRepository._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get profiles =>
      _db.collection('profiles');
  CollectionReference<Map<String, dynamic>> get _usernames =>
      _db.collection('usernames');
  CollectionReference<Map<String, dynamic>> get _follows =>
      _db.collection('follows');
  CollectionReference<Map<String, dynamic>> get connections =>
      _db.collection('connections');
  CollectionReference<Map<String, dynamic>> get _blocks =>
      _db.collection('blocks');

  String get myUid {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) throw const SocialException('Please sign in first.');
    return u.uid;
  }

  /// Messaging needs a real account — guests (anonymous) can't be contacted.
  static bool get canUseMessaging {
    final u = FirebaseAuth.instance.currentUser;
    return u != null && !u.isAnonymous;
  }

  static final usernamePattern = RegExp(r'^[a-z0-9_.]{3,20}$');

  // ─── Profiles ─────────────────────────────────────────────────────────────

  Future<SocialProfile?> getProfile(String uid) async {
    final d = await profiles.doc(uid).get();
    return d.exists ? SocialProfile.fromDoc(d) : null;
  }

  Stream<SocialProfile?> watchProfile(String uid) => profiles
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? SocialProfile.fromDoc(d) : null);

  Future<SocialProfile?> myProfile() => getProfile(myUid);

  Future<bool> isUsernameAvailable(String username) async {
    final d = await _usernames.doc(username.toLowerCase()).get();
    return !d.exists || d.data()?['uid'] == myUid;
  }

  /// Suggest a free username from a display name, e.g. "Ali Khan" → "alikhan".
  Future<String> suggestUsername(String name) async {
    var base = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_.]'), '')
        .replaceAll(RegExp(r'^[._]+'), '');
    if (base.length < 3) base = 'ishara$base';
    if (base.length > 16) base = base.substring(0, 16);
    if (await isUsernameAvailable(base)) return base;
    for (var i = 0; i < 6; i++) {
      final n = (DateTime.now().microsecondsSinceEpoch + i * 7919) % 10000;
      final candidate = '$base$n';
      if (await isUsernameAvailable(candidate)) return candidate;
    }
    return '$base${DateTime.now().millisecondsSinceEpoch % 100000}';
  }

  /// Create or update my public profile. The username reservation and the
  /// profile are written in one transaction so two people can never end up
  /// with the same username.
  Future<void> saveMyProfile({
    required String name,
    required String username,
    required String bio,
  }) async {
    final uid = myUid;
    final uname = username.trim().toLowerCase();
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 50) {
      throw const SocialException('Name must be 1–50 characters.');
    }
    if (!usernamePattern.hasMatch(uname)) {
      throw const SocialException(
          'Username: 3–20 characters, letters, numbers, "_" or "." only.');
    }
    if (bio.trim().length > 160) {
      throw const SocialException('Bio can be at most 160 characters.');
    }
    final photo = FirebaseAuth.instance.currentUser?.photoURL;
    final profileRef = profiles.doc(uid);
    final newNameRef = _usernames.doc(uname);

    await _db.runTransaction((tx) async {
      final current = await tx.get(profileRef);
      final taken = await tx.get(newNameRef);
      if (taken.exists && taken.data()?['uid'] != uid) {
        throw const SocialException('That username is already taken.');
      }
      final oldName = current.data()?['usernameLower'] as String?;
      if (oldName != null && oldName != uname) {
        tx.delete(_usernames.doc(oldName));
      }
      if (!taken.exists) {
        tx.set(newNameRef, {'uid': uid});
      }
      final data = <String, dynamic>{
        'uid': uid,
        'name': cleanName,
        'nameLower': cleanName.toLowerCase(),
        'username': uname,
        'usernameLower': uname,
        'bio': bio.trim(),
        'photoUrl': photo ?? '',
        'online': true,
        'lastSeen': FieldValue.serverTimestamp(),
      };
      if (!current.exists) {
        data['createdAt'] = FieldValue.serverTimestamp();
        tx.set(profileRef, data);
      } else {
        tx.update(profileRef, data);
      }
    });
  }

  /// Prefix search on name and username (case-insensitive). Hides me and
  /// anyone in a block relationship with me.
  Future<List<SocialProfile>> search(String query) async {
    final q = query.trim().toLowerCase().replaceAll('@', '');
    if (q.isEmpty) return [];
    final end = '$q';
    final results = await Future.wait([
      profiles
          .where('usernameLower', isGreaterThanOrEqualTo: q)
          .where('usernameLower', isLessThanOrEqualTo: end)
          .limit(20)
          .get(),
      profiles
          .where('nameLower', isGreaterThanOrEqualTo: q)
          .where('nameLower', isLessThanOrEqualTo: end)
          .limit(20)
          .get(),
    ]);
    final hidden = await blockedEitherWay();
    final me = myUid;
    final seen = <String>{};
    final out = <SocialProfile>[];
    for (final snap in results) {
      for (final d in snap.docs) {
        if (d.id == me || hidden.contains(d.id) || !seen.add(d.id)) continue;
        out.add(SocialProfile.fromDoc(d));
      }
    }
    return out;
  }

  /// People you may know: those who follow you (but you're not connected
  /// to), then the newest members. Excludes me, connections, pending
  /// requests and blocked users.
  Future<List<SocialProfile>> suggestions() async {
    final me = myUid;
    final results = await Future.wait([
      _follows.where('followeeId', isEqualTo: me).limit(30).get(),
      profiles.orderBy('createdAt', descending: true).limit(40).get(),
      connections.where('users', arrayContains: me).get(),
    ]);
    final exclude = <String>{me, ...await blockedEitherWay()};
    for (final d in results[2].docs) {
      exclude.addAll(List<String>.from(d.data()['users'] ?? const []));
    }
    final followerIds = results[0]
        .docs
        .map((d) => d.data()['followerId'] as String)
        .where((id) => !exclude.contains(id))
        .toList();
    final out = <SocialProfile>[];
    final seen = <String>{};
    for (final p in await profilesFor(followerIds)) {
      if (seen.add(p.uid)) out.add(p);
    }
    for (final d
        in results[1].docs) {
      if (exclude.contains(d.id) || !seen.add(d.id)) continue;
      out.add(SocialProfile.fromDoc(d));
    }
    return out.take(25).toList();
  }

  /// Fetch many profiles (Firestore `in` queries are capped at 30 ids).
  Future<List<SocialProfile>> profilesFor(Iterable<String> uids) async {
    final ids = uids.toSet().toList();
    final out = <SocialProfile>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, i + 30 > ids.length ? ids.length : i + 30);
      final snap =
          await profiles.where(FieldPath.documentId, whereIn: chunk).get();
      out.addAll(snap.docs.map(SocialProfile.fromDoc));
    }
    return out;
  }

  // ─── Follows ──────────────────────────────────────────────────────────────

  Stream<bool> watchIsFollowing(String other) => _follows
      .doc('${myUid}_$other')
      .snapshots()
      .map((d) => d.exists);

  Future<void> follow(String other) async {
    final me = myUid;
    if (other == me) throw const SocialException("You can't follow yourself.");
    await _guardNotBlocked(other);
    await _follows.doc('${me}_$other').set({
      'followerId': me,
      'followeeId': other,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unfollow(String other) =>
      _follows.doc('${myUid}_$other').delete();

  /// Remove someone who follows me.
  Future<void> removeFollower(String other) =>
      _follows.doc('${other}_$myUid').delete();

  Stream<List<String>> watchFollowerIds(String uid) => _follows
      .where('followeeId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()['followerId'] as String).toList());

  Stream<List<String>> watchFollowingIds(String uid) => _follows
      .where('followerId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()['followeeId'] as String).toList());

  Future<int> followerCount(String uid) async =>
      (await _follows.where('followeeId', isEqualTo: uid).count().get())
          .count ??
      0;

  Future<int> followingCount(String uid) async =>
      (await _follows.where('followerId', isEqualTo: uid).count().get())
          .count ??
      0;

  // ─── Connections ──────────────────────────────────────────────────────────

  Stream<List<Connection>> watchMyConnections() {
    final me = myUid;
    return connections
        .where('users', arrayContains: me)
        .snapshots()
        .map((s) => s.docs.map(Connection.fromDoc).toList());
  }

  Stream<Connection?> watchConnectionWith(String other) => connections
      .doc(pairId(myUid, other))
      .snapshots()
      .map((d) => d.exists ? Connection.fromDoc(d) : null);

  Future<Connection?> connectionWith(String other) async {
    final d = await connections.doc(pairId(myUid, other)).get();
    return d.exists ? Connection.fromDoc(d) : null;
  }

  Future<bool> areConnected(String other) async =>
      (await connectionWith(other))?.accepted ?? false;

  /// Send a request. If the other person already asked me, accept theirs
  /// instead of creating a duplicate.
  Future<void> sendRequest(String other) async {
    final me = myUid;
    if (other == me) {
      throw const SocialException("You can't connect with yourself.");
    }
    await _guardNotBlocked(other);
    final ref = connections.doc(pairId(me, other));
    final existing = await ref.get();
    if (existing.exists) {
      final c = Connection.fromDoc(existing);
      if (c.accepted) throw const SocialException('You are already connected.');
      if (c.requesterId == me) {
        throw const SocialException('Request already sent.');
      }
      return acceptRequest(other);
    }
    await ref.set({
      'users': [me, other],
      'requesterId': me,
      'recipientId': other,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> acceptRequest(String other) async {
    await _guardNotBlocked(other);
    await connections.doc(pairId(myUid, other)).update({
      'status': 'accepted',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Cancel my outgoing request, reject an incoming one, or remove an
  /// existing connection — all the same delete.
  Future<void> removeConnection(String other) =>
      connections.doc(pairId(myUid, other)).delete();

  // ─── Blocking ─────────────────────────────────────────────────────────────

  Stream<bool> watchIBlocked(String other) =>
      _blocks.doc('${myUid}_$other').snapshots().map((d) => d.exists);

  Stream<bool> watchBlockedMe(String other) =>
      _blocks.doc('${other}_$myUid').snapshots().map((d) => d.exists);

  Future<bool> isBlockedEitherWay(String other) async {
    final me = myUid;
    final r = await Future.wait([
      _blocks.doc('${me}_$other').get(),
      _blocks.doc('${other}_$me').get(),
    ]);
    return r.any((d) => d.exists);
  }

  Future<void> _guardNotBlocked(String other) async {
    if (await isBlockedEitherWay(other)) {
      throw const SocialException('This action is unavailable for this user.');
    }
  }

  /// Uids I blocked + uids who blocked me.
  Future<Set<String>> blockedEitherWay() async {
    final me = myUid;
    final r = await Future.wait([
      _blocks.where('blockerId', isEqualTo: me).get(),
      _blocks.where('blockedId', isEqualTo: me).get(),
    ]);
    return {
      ...r[0].docs.map((d) => d.data()['blockedId'] as String),
      ...r[1].docs.map((d) => d.data()['blockerId'] as String),
    };
  }

  Stream<List<String>> watchMyBlockedIds() => _blocks
      .where('blockerId', isEqualTo: myUid)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()['blockedId'] as String).toList());

  /// Block: also drops the connection and follows in both directions.
  Future<void> block(String other) async {
    final me = myUid;
    if (other == me) throw const SocialException("You can't block yourself.");
    final batch = _db.batch();
    batch.set(_blocks.doc('${me}_$other'), {
      'blockerId': me,
      'blockedId': other,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    // Cleanup after the block exists; each is a no-op if already absent.
    await Future.wait([
      connections.doc(pairId(me, other)).delete(),
      _follows.doc('${me}_$other').delete(),
      _follows.doc('${other}_$me').delete(),
    ].map((f) => f.catchError((_) {})));
  }

  Future<void> unblock(String other) =>
      _blocks.doc('${myUid}_$other').delete();

  // ─── Account deletion ─────────────────────────────────────────────────────

  /// Remove my public footprint (profile, username, follows, connections,
  /// blocks I created). Called before the account itself is deleted.
  Future<void> deleteMyFootprint() async {
    final me = myUid;
    final profile = await profiles.doc(me).get();
    final uname = profile.data()?['usernameLower'] as String?;
    final r = await Future.wait([
      _follows.where('followerId', isEqualTo: me).get(),
      _follows.where('followeeId', isEqualTo: me).get(),
      connections.where('users', arrayContains: me).get(),
      _blocks.where('blockerId', isEqualTo: me).get(),
    ]);
    final refs = <DocumentReference>[
      for (final s in r) ...s.docs.map((d) => d.reference),
      if (uname != null) _usernames.doc(uname),
      profiles.doc(me),
    ];
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(i).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
