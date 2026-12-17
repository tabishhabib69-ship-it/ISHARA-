import '../../l10n/app_lang.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../../widgets/glass.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'follow_list_screen.dart';
import 'profile_setup_screen.dart';

/// Another user's (or my own) public profile with relationship actions.
class UserProfileScreen extends StatefulWidget {
  final String uid;
  const UserProfileScreen({super.key, required this.uid});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _social = SocialRepository.instance;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  bool get _isMe => widget.uid == _me;

  final List<StreamSubscription> _subs = [];
  SocialProfile? _profile;
  bool _loaded = false;
  Object? _error;
  Connection? _connection;
  bool _following = false;
  bool _iBlocked = false;
  bool _blockedMe = false;
  int? _followers;
  int? _followingCount;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _subs.add(_social.watchProfile(widget.uid).listen(
        (p) => setState(() {
              _profile = p;
              _loaded = true;
              _error = null;
            }),
        onError: (e) => setState(() {
              _error = e;
              _loaded = true;
            })));
    if (!_isMe) {
      _subs.addAll([
        _social.watchConnectionWith(widget.uid).listen(
            (c) => setState(() => _connection = c),
            onError: (_) {}),
        _social.watchIsFollowing(widget.uid).listen((f) {
          setState(() => _following = f);
          _loadCounts();
        }, onError: (_) {}),
        _social.watchIBlocked(widget.uid).listen(
            (b) => setState(() => _iBlocked = b),
            onError: (_) {}),
        _social.watchBlockedMe(widget.uid).listen(
            (b) => setState(() => _blockedMe = b),
            onError: (_) {}),
      ]);
    }
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    try {
      final r = await Future.wait([
        _social.followerCount(widget.uid),
        _social.followingCount(widget.uid),
      ]);
      if (mounted) {
        setState(() {
          _followers = r[0];
          _followingCount = r[1];
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _run(String key, Future<void> Function() action,
      {String? done}) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      await action();
      if (done != null && mounted) {
        CustomErrorUI.showSnackBar(context, done, isError: false);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: poppins(18, weight: FontWeight.w700)),
        content: Text(body, style: poppins(14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action,
                  style: const TextStyle(
                      color: AppColors.error, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    return r == true;
  }

  String get _name => _profile?.name ?? 'this user';

  Future<void> _menu(String v) async {
    switch (v) {
      case 'remove':
        if (await _confirm('Remove connection?',
            'You and $_name will no longer be able to message each other.',
            'Remove')) {
          await _run('remove', () => _social.removeConnection(widget.uid),
              done: 'Connection removed');
        }
      case 'block':
        if (await _confirm(
            'Block $_name?',
            'They will not be able to message you, follow you or send '
                'requests. Your connection will be removed.',
            'Block')) {
          await _run('block', () => _social.block(widget.uid),
              done: '$_name blocked');
        }
      case 'unblock':
        await _run('block', () => _social.unblock(widget.uid),
            done: '$_name unblocked');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MessagingScaffold(
      title: _isMe ? 'My profile' : 'Profile',
      actions: [
        if (_isMe)
          IconButton(
            tooltip: tl('Edit profile'),
            icon: Icon(Icons.edit_rounded, color: titleColor(isDark)),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ProfileSetupScreen(editing: true))),
          )
        else if (_profile != null || _iBlocked)
          PopupMenuButton<String>(
            tooltip: tl('More options'),
            icon: Icon(Icons.more_vert_rounded, color: titleColor(isDark)),
            onSelected: _menu,
            itemBuilder: (_) => [
              if (_connection?.accepted == true)
                const PopupMenuItem(
                    value: 'remove', child: Text('Remove connection')),
              PopupMenuItem(
                  value: _iBlocked ? 'unblock' : 'block',
                  child: Text(_iBlocked ? 'Unblock' : 'Block')),
            ],
          ),
      ],
      body: _body(isDark),
    );
  }

  Widget _body(bool isDark) {
    if (!_loaded) return const LoadingState();
    if (_error != null) return StateMessage.error(_error, onRetry: _listen);
    final p = _profile;
    if (p == null || (_blockedMe && !_iBlocked)) {
      return const StateMessage(
        icon: Icons.person_off_rounded,
        title: 'Profile unavailable',
        message: 'This account may have been deleted or is not available.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        GlassCard(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(children: [
            UserAvatar(profile: p, size: 104, showPresence: !_iBlocked),
            const SizedBox(height: 14),
            Text(p.name,
                textAlign: TextAlign.center,
                style: poppins(22,
                    weight: FontWeight.w800, color: titleColor(isDark))),
            Text('@${p.username}',
                style: poppins(14,
                    weight: FontWeight.w600, color: AppColors.primary)),
            if (!_iBlocked) ...[
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle,
                    size: 10,
                    color: p.isOnlineNow
                        ? const Color(0xFF2ECC71)
                        : subColor(isDark)),
                const SizedBox(width: 6),
                Text(presenceLabel(p),
                    style: poppins(12.5, color: subColor(isDark))),
              ]),
            ],
            if (p.bio.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(p.bio,
                  textAlign: TextAlign.center,
                  style: poppins(14,
                      color: titleColor(isDark).withValues(alpha: 0.85),
                      height: 1.5)),
            ],
            const SizedBox(height: 18),
            Row(children: [
              _stat('Followers', _followers, 0, isDark),
              Container(width: 1, height: 36, color: glassRim(isDark)),
              _stat('Following', _followingCount, 1, isDark),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        if (!_isMe) _actions(isDark),
      ],
    );
  }

  Widget _stat(String label, int? n, int tab, bool isDark) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _iBlocked
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => FollowListScreen(
                          uid: widget.uid,
                          name: _profile?.name ?? '',
                          initialTab: tab))).then((_) => _loadCounts()),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Text(n == null ? '–' : '$n',
                  style: poppins(19,
                      weight: FontWeight.w800, color: titleColor(isDark))),
              Text(label, style: poppins(12, color: subColor(isDark))),
            ]),
          ),
        ),
      );

  Widget _actions(bool isDark) {
    if (_iBlocked) {
      return Column(children: [
        Text('You blocked this user.',
            style: poppins(14, color: subColor(isDark))),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: PrimaryButton(
              label: 'Unblock',
              icon: Icons.lock_open_rounded,
              busy: _busy == 'block',
              onPressed: () => _menu('unblock')),
        ),
      ]);
    }
    final status = _connection?.statusFor(_me) ?? ConnectionStatus.none;
    final followBtn = PrimaryButton(
      label: _following ? 'Following' : 'Follow',
      icon: _following ? Icons.check_rounded : Icons.person_add_alt_1_rounded,
      outlined: _following,
      color: AppColors.secondary,
      busy: _busy == 'follow',
      onPressed: () => _run(
          'follow',
          () => _following
              ? _social.unfollow(widget.uid)
              : _social.follow(widget.uid)),
    );

    Widget connectArea;
    switch (status) {
      case ConnectionStatus.none:
        connectArea = PrimaryButton(
          label: 'Connect',
          icon: Icons.link_rounded,
          busy: _busy == 'connect',
          onPressed: () => _run('connect', () => _social.sendRequest(widget.uid),
              done: 'Connection request sent'),
        );
      case ConnectionStatus.outgoing:
        connectArea = PrimaryButton(
          label: 'Cancel request',
          icon: Icons.hourglass_top_rounded,
          outlined: true,
          busy: _busy == 'connect',
          onPressed: () => _run(
              'connect', () => _social.removeConnection(widget.uid),
              done: 'Request cancelled'),
        );
      case ConnectionStatus.incoming:
        connectArea = Row(children: [
          Expanded(
            child: PrimaryButton(
              label: 'Accept',
              icon: Icons.check_rounded,
              busy: _busy == 'accept',
              onPressed: () => _run(
                  'accept', () => _social.acceptRequest(widget.uid),
                  done: 'You are now connected'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PrimaryButton(
              label: 'Reject',
              outlined: true,
              color: AppColors.error,
              busy: _busy == 'reject',
              onPressed: () => _run(
                  'reject', () => _social.removeConnection(widget.uid)),
            ),
          ),
        ]);
      case ConnectionStatus.connected:
        connectArea = PrimaryButton(
          label: 'Message',
          icon: Icons.chat_rounded,
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ChatScreen(otherUid: widget.uid))),
        );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (status == ConnectionStatus.incoming)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text('$_name wants to connect with you',
              textAlign: TextAlign.center,
              style: poppins(14,
                  weight: FontWeight.w600, color: titleColor(isDark))),
        ),
      connectArea,
      const SizedBox(height: 10),
      followBtn,
      if (status == ConnectionStatus.connected) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.verified_rounded,
              size: 16, color: AppColors.secondary),
          const SizedBox(width: 6),
          Flexible(child: Text('Connected — you can message each other',
              style: poppins(12.5, color: subColor(isDark)), overflow: TextOverflow.ellipsis, maxLines: 2)),
        ]),
      ] else if (status == ConnectionStatus.none) ...[
        const SizedBox(height: 10),
        Text('Only accepted connections can send private messages.',
            textAlign: TextAlign.center,
            style: poppins(12.5, color: subColor(isDark))),
      ],
    ]);
  }
}
