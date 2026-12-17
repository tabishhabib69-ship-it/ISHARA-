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
import 'user_profile_screen.dart';

/// Followers / Following of any user. On my own lists I can unfollow,
/// remove a follower, or follow back.
class FollowListScreen extends StatefulWidget {
  final String uid;
  final String name;
  final int initialTab;
  const FollowListScreen(
      {super.key, required this.uid, this.name = '', this.initialTab = 0});

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  final _social = SocialRepository.instance;
  late int _tab = widget.initialTab;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  bool get _mine => widget.uid == _me;

  late final Stream<List<String>> _followers =
      _social.watchFollowerIds(widget.uid);
  late final Stream<List<String>> _following =
      _social.watchFollowingIds(widget.uid);
  // My own following set, to show "Follow back" / "Following" on rows.
  late final Stream<List<String>> _myFollowing =
      _social.watchFollowingIds(_me);

  final Set<String> _busy = {};

  Future<void> _run(String uid, Future<void> Function() f) async {
    setState(() => _busy.add(uid));
    try {
      await f();
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MessagingScaffold(
      title: _mine
          ? 'Followers & following'
          : (widget.name.isEmpty ? 'Followers' : widget.name),
      body: Column(children: [
        PillTabs(
            labels: const ['Followers', 'Following'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: StreamBuilder<List<String>>(
            stream: _myFollowing,
            builder: (context, mySnap) {
              final iFollow = (mySnap.data ?? const []).toSet();
              return ProfileIdList(
                key: ValueKey(_tab),
                ids: _tab == 0 ? _followers : _following,
                empty: StateMessage(
                  icon: _tab == 0
                      ? Icons.people_outline_rounded
                      : Icons.person_search_rounded,
                  title: _tab == 0 ? 'No followers yet' : 'Not following anyone',
                  message: _mine && _tab == 1
                      ? 'Find people in Discover and follow them.'
                      : null,
                ),
                builder: (_, list) => ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: list.length,
                  itemBuilder: (_, i) =>
                      _row(list[i], iFollow.contains(list[i].uid), isDark),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _row(SocialProfile p, bool iFollowThem, bool isDark) {
    Widget? trailing;
    final busy = _busy.contains(p.uid);
    if (p.uid == _me) {
      trailing = Text('You',
          style: poppins(12.5, weight: FontWeight.w700, color: subColor(isDark)));
    } else if (_mine && _tab == 1) {
      trailing = _smallBtn('Unfollow', busy, outlined: true,
          onTap: () => _run(p.uid, () => _social.unfollow(p.uid)));
    } else if (_mine && _tab == 0) {
      trailing = Row(mainAxisSize: MainAxisSize.min, children: [
        if (!iFollowThem)
          _smallBtn('Follow back', busy,
              onTap: () => _run(p.uid, () => _social.follow(p.uid))),
        PopupMenuButton<String>(
          tooltip: tl('More'),
          icon: Icon(Icons.more_vert_rounded, color: subColor(isDark)),
          onSelected: (_) =>
              _run(p.uid, () => _social.removeFollower(p.uid)),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'remove', child: Text('Remove follower')),
          ],
        ),
      ]);
    } else if (!iFollowThem) {
      trailing = _smallBtn('Follow', busy,
          onTap: () => _run(p.uid, () => _social.follow(p.uid)));
    }
    return ProfileTile(
      profile: p,
      showBio: false,
      trailing: trailing,
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => UserProfileScreen(uid: p.uid))),
    );
  }

  Widget _smallBtn(String label, bool busy,
      {bool outlined = false, required VoidCallback onTap}) {
    return SizedBox(
      height: 36,
      child: outlined
          ? OutlinedButton(
              onPressed: busy ? null : onTap,
              style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              child: Text(label, style: poppins(12.5, weight: FontWeight.w700)),
            )
          : ElevatedButton(
              onPressed: busy ? null : onTap,
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.button,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              child: Text(label, style: poppins(12.5, weight: FontWeight.w700)),
            ),
    );
  }
}
