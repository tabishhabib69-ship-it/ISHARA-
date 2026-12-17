import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import 'user_profile_screen.dart';

/// Search registered users by name or username, plus suggestions.
class DiscoverPeopleScreen extends StatefulWidget {
  const DiscoverPeopleScreen({super.key});

  @override
  State<DiscoverPeopleScreen> createState() => _DiscoverPeopleScreenState();
}

class _DiscoverPeopleScreenState extends State<DiscoverPeopleScreen> {
  final _social = SocialRepository.instance;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  final _search = TextEditingController();
  Timer? _debounce;

  String _query = '';
  List<SocialProfile>? _results;
  List<SocialProfile>? _suggested;
  Object? _error;
  bool _searching = false;

  /// Live relationship state for the trailing buttons.
  Map<String, Connection> _connections = {};
  StreamSubscription<List<Connection>>? _connSub;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
    _connSub = _social.watchMyConnections().listen((l) {
      setState(() => _connections = {for (final c in l) c.otherOf(_me): c});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _connSub?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    setState(() => _error = null);
    try {
      final s = await _social.suggestions();
      if (mounted) setState(() => _suggested = s);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _onQuery(String v) {
    _debounce?.cancel();
    final q = v.trim();
    setState(() {
      _query = q;
      if (q.isEmpty) {
        _results = null;
        _searching = false;
      }
    });
    if (q.isEmpty) return;
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    try {
      final r = await _social.search(q);
      if (mounted && q == _query) {
        setState(() {
          _results = r;
          _searching = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && q == _query) {
        setState(() {
          _error = e;
          _searching = false;
        });
      }
    }
  }

  Future<void> _connect(SocialProfile p) async {
    setState(() => _busy.add(p.uid));
    try {
      await _social.sendRequest(p.uid);
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'Request sent to ${p.name}',
            isError: false);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(p.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MessagingScaffold(
      title: 'Discover people',
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SearchField(
            controller: _search,
            hint: 'Search by name or @username',
            onChanged: _onQuery,
          ),
        ),
        Expanded(child: _content()),
      ]),
    );
  }

  Widget _content() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_query.isNotEmpty) {
      if (_searching && _results == null) return const LoadingState();
      if (_error != null && _results == null) {
        return StateMessage.error(_error, onRetry: () => _runSearch(_query));
      }
      final r = _results ?? const [];
      if (r.isEmpty && !_searching) {
        return StateMessage(
          icon: Icons.person_search_rounded,
          title: 'No one found',
          message: 'No Ishara user matches "$_query". Try their exact '
              'username or the start of their name.',
        );
      }
      return Column(children: [
        if (_searching)
          const LinearProgressIndicator(
              minHeight: 2, color: AppColors.primary),
        Expanded(child: _list(r)),
      ]);
    }

    if (_suggested == null) {
      return _error != null
          ? StateMessage.error(_error, onRetry: _loadSuggestions)
          : const LoadingState();
    }
    if (_suggested!.isEmpty) {
      return const StateMessage(
        icon: Icons.travel_explore_rounded,
        title: 'Search for people',
        message: 'Type a name or username above to find people on Ishara.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadSuggestions,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
            child: Text('Suggested for you',
                style: poppins(14,
                    weight: FontWeight.w700, color: subColor(isDark))),
          ),
          for (final p in _suggested!) _row(p),
        ],
      ),
    );
  }

  Widget _list(List<SocialProfile> list) => ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: list.length,
        itemBuilder: (_, i) => _row(list[i]),
      );

  Widget _row(SocialProfile p) {
    final c = _connections[p.uid];
    final status = c?.statusFor(_me) ?? ConnectionStatus.none;
    final busy = _busy.contains(p.uid);
    Widget trailing;
    switch (status) {
      case ConnectionStatus.none:
        trailing = SizedBox(
          height: 36,
          child: ElevatedButton.icon(
            onPressed: busy ? null : () => _connect(p),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
            label: Text('Connect', style: poppins(12.5, weight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
          ),
        );
      case ConnectionStatus.outgoing:
        trailing = _chip('Requested', Icons.hourglass_top_rounded);
      case ConnectionStatus.incoming:
        trailing = _chip('Respond', Icons.mark_email_unread_rounded);
      case ConnectionStatus.connected:
        trailing = _chip('Connected', Icons.check_circle_rounded);
    }
    return ProfileTile(
      profile: p,
      trailing: trailing,
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => UserProfileScreen(uid: p.uid))),
    );
  }

  Widget _chip(String label, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.secondary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: AppColors.secondary),
          const SizedBox(width: 4),
          Text(label,
              style: poppins(12,
                  weight: FontWeight.w700, color: AppColors.secondary)),
        ]),
      );
}
