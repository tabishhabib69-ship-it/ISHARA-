import 'package:flutter/foundation.dart';

import 'models.dart';
import 'social_repository.dart';

/// In-memory cache of other users' public profiles, so lists can search by
/// name without one round trip per row. Live presence still comes from each
/// row's own profile listener.
class ProfileCache {
  ProfileCache._();
  static final ProfileCache instance = ProfileCache._();

  final Map<String, SocialProfile> _byUid = {};
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  SocialProfile? operator [](String uid) => _byUid[uid];

  void put(SocialProfile p) {
    _byUid[p.uid] = p;
  }

  /// Load any of [uids] not cached yet.
  Future<void> ensure(Iterable<String> uids) async {
    final missing = uids.where((u) => u.isNotEmpty && !_byUid.containsKey(u));
    if (missing.isEmpty) return;
    try {
      final list = await SocialRepository.instance.profilesFor(missing);
      for (final p in list) {
        _byUid[p.uid] = p;
      }
      version.value++;
    } catch (_) {/* rows fall back to their own listeners */}
  }
}
