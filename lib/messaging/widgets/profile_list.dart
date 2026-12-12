import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../profile_cache.dart';
import '../social_repository.dart';
import 'common.dart';

/// Turns a live stream of user ids into a live list of profiles, with
/// loading / empty / error states handled.
class ProfileIdList extends StatefulWidget {
  final Stream<List<String>> ids;
  final Widget empty;
  final Widget Function(BuildContext, List<SocialProfile>) builder;

  /// Optional client-side filter (e.g. search box).
  final bool Function(SocialProfile)? where;

  const ProfileIdList({
    super.key,
    required this.ids,
    required this.empty,
    required this.builder,
    this.where,
  });

  @override
  State<ProfileIdList> createState() => _ProfileIdListState();
}

class _ProfileIdListState extends State<ProfileIdList> {
  StreamSubscription<List<String>>? _sub;
  List<SocialProfile>? _profiles;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant ProfileIdList old) {
    super.didUpdateWidget(old);
    if (old.ids != widget.ids) _subscribe();
  }

  void _subscribe() {
    _sub?.cancel();
    setState(() {
      _profiles = null;
      _error = null;
    });
    _sub = widget.ids.listen((ids) async {
      final gen = ++_generation;
      try {
        final list = await SocialRepository.instance.profilesFor(ids);
        for (final p in list) {
          ProfileCache.instance.put(p);
        }
        // Keep the stream's order (newest first where it matters).
        final byId = {for (final p in list) p.uid: p};
        final ordered = [
          for (final id in ids)
            if (byId[id] != null) byId[id]!
        ];
        if (mounted && gen == _generation) {
          setState(() {
            _profiles = ordered;
            _error = null;
          });
        }
      } catch (e) {
        if (mounted && gen == _generation) setState(() => _error = e);
      }
    }, onError: (e) {
      if (mounted) setState(() => _error = e);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _profiles == null) {
      return StateMessage.error(_error, onRetry: _subscribe);
    }
    final all = _profiles;
    if (all == null) return const LoadingState();
    final list = widget.where == null ? all : all.where(widget.where!).toList();
    if (list.isEmpty) return widget.empty;
    return widget.builder(context, list);
  }
}
