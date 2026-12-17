import '../../l10n/app_lang.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/glass.dart';
import '../chat_repository.dart';
import '../messaging_hub.dart';
import '../models.dart';
import '../profile_cache.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import 'blocked_users_screen.dart';
import 'chat_screen.dart';
import 'connection_requests_screen.dart';
import 'discover_people_screen.dart';
import 'follow_list_screen.dart';
import 'my_connections_screen.dart';
import 'user_profile_screen.dart';

/// The messaging home: all my conversations, newest first, with unread
/// counts, typing state, search, and shortcuts to the social screens.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  final _search = TextEditingController();
  String _q = '';

  StreamSubscription<List<Conversation>>? _sub;
  List<Conversation>? _convs;
  Object? _error;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _subscribe();
    // Refresh relative stamps / typing expiry.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  void _subscribe() {
    _sub?.cancel();
    setState(() => _error = null);
    _sub = ChatRepository.instance.watchMyConversations().listen((list) {
      ProfileCache.instance.ensure(list.map((c) => c.otherOf(_me)));
      setState(() {
        _convs = list;
        _error = null;
      });
    }, onError: (e) => setState(() => _error = e));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _go(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _menu(String v) {
    switch (v) {
      case 'profile':
        _go(UserProfileScreen(uid: _me));
      case 'connections':
        _go(const MyConnectionsScreen());
      case 'follows':
        _go(FollowListScreen(uid: _me));
      case 'requests':
        _go(const ConnectionRequestsScreen());
      case 'blocked':
        _go(const BlockedUsersScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tc = titleColor(isDark);
    return MessagingScaffold(
      title: 'Messages',
      actions: [
        IconButton(
          tooltip: tl('Discover people'),
          icon: Icon(Icons.person_search_rounded, color: tc),
          onPressed: () => _go(const DiscoverPeopleScreen()),
        ),
        PopupMenuButton<String>(
          tooltip: tl('More'),
          icon: Icon(Icons.more_vert_rounded, color: tc),
          onSelected: _menu,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'profile', child: Text('My profile')),
            PopupMenuItem(value: 'connections', child: Text('My connections')),
            PopupMenuItem(
                value: 'follows', child: Text('Followers & following')),
            PopupMenuItem(value: 'requests', child: Text('Connection requests')),
            PopupMenuItem(value: 'blocked', child: Text('Blocked users')),
          ],
        ),
      ],
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FloatingActionButton.extended(
          heroTag: 'new_chat',
          backgroundColor: AppColors.button,
          foregroundColor: Colors.white,
          onPressed: () => _go(const MyConnectionsScreen(startChat: true)),
          icon: const Icon(Icons.edit_square),
          label: Text('New chat', style: poppins(14, weight: FontWeight.w700)),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: SearchField(
            controller: _search,
            hint: 'Search conversations',
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
        ),
        _shortcuts(isDark),
        Expanded(child: _list(isDark)),
      ]),
    );
  }

  Widget _shortcuts(bool isDark) {
    Widget chip(IconData icon, String label, VoidCallback onTap,
            {ValueListenable<int>? badge}) =>
        Expanded(
          child: Material(
            color: glassFill(isDark),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: glassRim(isDark)),
                ),
                child: Column(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    Icon(icon, color: AppColors.primary, size: 24),
                    if (badge != null)
                      Positioned(
                        right: -14,
                        top: -8,
                        child: ValueListenableBuilder<int>(
                          valueListenable: badge,
                          builder: (_, n, __) =>
                              CountBadge(count: n, color: AppColors.error),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 1,
                      style: poppins(11.5,
                          weight: FontWeight.w600,
                          color: titleColor(isDark))),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(children: [
        chip(Icons.mark_email_unread_rounded, 'Requests',
            () => _go(const ConnectionRequestsScreen()),
            badge: MessagingHub.instance.incomingRequests),
        const SizedBox(width: 8),
        chip(Icons.diversity_3_rounded, 'Connections',
            () => _go(const MyConnectionsScreen())),
        const SizedBox(width: 8),
        chip(Icons.person_add_alt_1_rounded, 'Discover',
            () => _go(const DiscoverPeopleScreen())),
      ]),
    );
  }

  Widget _list(bool isDark) {
    final convs = _convs;
    if (convs == null) {
      return _error != null
          ? StateMessage.error(_error, onRetry: _subscribe)
          : const LoadingState();
    }
    return ValueListenableBuilder<int>(
      valueListenable: ProfileCache.instance.version,
      builder: (_, __, ___) {
        final visible = convs.where((c) => c.lastVisibleTo(_me)).where((c) {
          if (_q.isEmpty) return true;
          final p = ProfileCache.instance[c.otherOf(_me)];
          return (p?.name.toLowerCase().contains(_q) ?? false) ||
              (p?.username.contains(_q) ?? false) ||
              (c.lastMessage?.text.toLowerCase().contains(_q) ?? false);
        }).toList();
        if (visible.isEmpty) {
          return _q.isNotEmpty
              ? StateMessage(
                  icon: Icons.search_off_rounded,
                  title: 'No conversations match "$_q"')
              : StateMessage(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'No conversations yet',
                  message: 'Connect with people, then start a chat. You can '
                      'type or sign your messages with the camera.',
                  actionLabel: 'Start a chat',
                  onAction: () =>
                      _go(const MyConnectionsScreen(startChat: true)),
                );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: visible.length,
          itemBuilder: (_, i) => _ConversationTile(
            key: ValueKey(visible[i].id),
            conv: visible[i],
            me: _me,
            onTap: () =>
                _go(ChatScreen(otherUid: visible[i].otherOf(_me))),
          ),
        );
      },
    );
  }
}

class _ConversationTile extends StatefulWidget {
  final Conversation conv;
  final String me;
  final VoidCallback onTap;
  const _ConversationTile(
      {super.key, required this.conv, required this.me, required this.onTap});

  @override
  State<_ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<_ConversationTile> {
  // One live profile listener per row (presence), kept across rebuilds.
  late final Stream<SocialProfile?> _profile = SocialRepository.instance
      .watchProfile(widget.conv.otherOf(widget.me));

  Conversation get conv => widget.conv;
  String get me => widget.me;
  VoidCallback get onTap => widget.onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final other = conv.otherOf(me);
    return StreamBuilder<SocialProfile?>(
      stream: _profile,
      initialData: ProfileCache.instance[other],
      builder: (context, snap) {
        final p = snap.data;
        final unread = conv.unreadFor(me);
        final lm = conv.lastMessage!;
        final typing = conv.isTyping(other);
        final mine = lm.senderId == me;
        final name = p?.name ?? 'Ishara user';

        Widget preview;
        if (typing) {
          preview = Text('typing…',
              style: poppins(13,
                  weight: FontWeight.w700, color: AppColors.secondary));
        } else {
          final muted = unread > 0 ? titleColor(isDark) : subColor(isDark);
          preview = Row(children: [
            if (mine && !lm.deleted) ...[
              Icon(
                _readByOther(lm) ? Icons.done_all_rounded : Icons.check_rounded,
                size: 16,
                color: _readByOther(lm)
                    ? AppColors.secondary
                    : subColor(isDark),
              ),
              const SizedBox(width: 3),
            ],
            if (lm.source == 'gesture' && !lm.deleted) ...[
              const Icon(Icons.front_hand_rounded,
                  size: 14, color: AppColors.secondary),
              const SizedBox(width: 3),
            ],
            Expanded(
              child: Text(
                lm.deleted
                    ? (mine
                        ? 'You deleted this message'
                        : 'This message was deleted')
                    : '${mine ? 'You: ' : ''}${lm.text}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: poppins(13,
                        weight:
                            unread > 0 ? FontWeight.w700 : FontWeight.w500,
                        color: muted)
                    .copyWith(
                        fontStyle:
                            lm.deleted ? FontStyle.italic : FontStyle.normal),
              ),
            ),
          ]);
        }

        return Semantics(
          button: true,
          label: '$name. ${unread > 0 ? '$unread unread. ' : ''}'
              '${typing ? 'typing' : lm.deleted ? 'deleted message' : lm.text}. '
              '${listStamp(lm.createdAt)}',
          excludeSemantics: true,
          child: GlassTile(
            onTap: onTap,
            leading: UserAvatar(profile: p, size: 54, showPresence: true),
            title: name,
            subtitleWidget: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: preview,
            ),
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(listStamp(lm.createdAt ?? conv.updatedAt),
                    style: poppins(11.5,
                        weight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
                        color: unread > 0
                            ? AppColors.secondary
                            : subColor(isDark))),
                const SizedBox(height: 6),
                unread > 0
                    ? CountBadge(count: unread)
                    : const SizedBox(height: 22),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _readByOther(LastMessage lm) {
    final r = conv.readAt[conv.otherOf(me)];
    return r != null && lm.createdAt != null && !r.isBefore(lm.createdAt!);
  }
}
