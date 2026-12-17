import '../../l10n/app_lang.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import '../widgets/profile_list.dart';
import 'chat_screen.dart';
import 'discover_people_screen.dart';
import 'user_profile_screen.dart';

/// My accepted connections. With [startChat] it doubles as the "new chat"
/// picker: tapping a person opens the conversation.
class MyConnectionsScreen extends StatefulWidget {
  final bool startChat;
  const MyConnectionsScreen({super.key, this.startChat = false});

  @override
  State<MyConnectionsScreen> createState() => _MyConnectionsScreenState();
}

class _MyConnectionsScreenState extends State<MyConnectionsScreen> {
  final _social = SocialRepository.instance;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  final _search = TextEditingController();
  String _q = '';

  late final Stream<List<String>> _ids = _social.watchMyConnections().map(
      (l) => (l.where((c) => c.accepted).toList()
            ..sort((a, b) => (b.updatedAt ?? DateTime(2000))
                .compareTo(a.updatedAt ?? DateTime(2000))))
          .map((c) => c.otherOf(_me))
          .toList());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _match(SocialProfile p) {
    if (_q.isEmpty) return true;
    return p.name.toLowerCase().contains(_q) ||
        p.username.toLowerCase().contains(_q);
  }

  void _openChat(SocialProfile p) {
    final route =
        MaterialPageRoute(builder: (_) => ChatScreen(otherUid: p.uid));
    widget.startChat
        ? Navigator.pushReplacement(context, route)
        : Navigator.push(context, route);
  }

  Future<void> _remove(SocialProfile p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${p.name}?',
            style: poppins(18, weight: FontWeight.w700)),
        content: Text(
            'You will no longer be able to message each other. '
            'Your chat history stays.',
            style: poppins(14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove',
                  style: TextStyle(
                      color: AppColors.error, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _social.removeConnection(p.uid);
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'Connection removed',
            isError: false);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MessagingScaffold(
      title: widget.startChat ? 'New chat' : 'My connections',
      subtitle: widget.startChat ? 'Choose a connection' : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SearchField(
            controller: _search,
            hint: 'Search connections',
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: ProfileIdList(
            ids: _ids,
            where: _match,
            empty: _q.isNotEmpty
                ? StateMessage(
                    icon: Icons.search_off_rounded,
                    title: 'No match for "$_q"')
                : StateMessage(
                    icon: Icons.diversity_3_rounded,
                    title: 'No connections yet',
                    message:
                        'Connect with people to message them. Find people '
                        'by name or username in Discover.',
                    actionLabel: 'Discover people',
                    onAction: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const DiscoverPeopleScreen())),
                  ),
            builder: (_, list) => ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                return ProfileTile(
                  profile: p,
                  onTap: widget.startChat
                      ? () => _openChat(p)
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => UserProfileScreen(uid: p.uid))),
                  trailing: widget.startChat
                      ? const Icon(Icons.chevron_right_rounded,
                          color: AppColors.primary)
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: tl('Message ${p.name}'),
                            icon: const Icon(Icons.chat_rounded,
                                color: AppColors.primary),
                            onPressed: () => _openChat(p),
                          ),
                          PopupMenuButton<String>(
                            tooltip: tl('More'),
                            icon: Icon(Icons.more_vert_rounded,
                                color: subColor(isDark)),
                            onSelected: (_) => _remove(p),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Remove connection')),
                            ],
                          ),
                        ]),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}
