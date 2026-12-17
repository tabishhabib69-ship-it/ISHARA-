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

/// Incoming requests (accept / reject) and sent requests (cancel).
class ConnectionRequestsScreen extends StatefulWidget {
  const ConnectionRequestsScreen({super.key});

  @override
  State<ConnectionRequestsScreen> createState() =>
      _ConnectionRequestsScreenState();
}

class _ConnectionRequestsScreenState extends State<ConnectionRequestsScreen> {
  final _social = SocialRepository.instance;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  int _tab = 0;
  final Set<String> _busy = {};

  late final Stream<List<Connection>> _all =
      _social.watchMyConnections().asBroadcastStream();

  List<Connection> _pending(List<Connection> l, bool incoming) => l
      .where((c) => !c.accepted && (c.recipientId == _me) == incoming)
      .toList()
    ..sort((a, b) => (b.createdAt ?? DateTime(2000))
        .compareTo(a.createdAt ?? DateTime(2000)));

  late final Stream<List<String>> _received = _all.map((l) =>
      _pending(l, true).map((c) => c.requesterId).toList());
  late final Stream<List<String>> _sent = _all.map((l) =>
      _pending(l, false).map((c) => c.recipientId).toList());

  Future<void> _run(String uid, Future<void> Function() f, String done) async {
    setState(() => _busy.add(uid));
    try {
      await f();
      if (mounted) CustomErrorUI.showSnackBar(context, done, isError: false);
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MessagingScaffold(
      title: 'Connection requests',
      body: Column(children: [
        PillTabs(
            labels: const ['Received', 'Sent'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: ProfileIdList(
            key: ValueKey(_tab),
            ids: _tab == 0 ? _received : _sent,
            empty: StateMessage(
              icon: _tab == 0
                  ? Icons.mark_email_unread_outlined
                  : Icons.outgoing_mail,
              title: _tab == 0 ? 'No pending requests' : 'No sent requests',
              message: _tab == 0
                  ? 'When someone wants to connect, you will see it here.'
                  : 'Requests you send appear here until they are answered.',
            ),
            builder: (_, list) => ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: list.length,
              itemBuilder: (_, i) => _row(list[i]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _row(SocialProfile p) {
    final busy = _busy.contains(p.uid);
    void open() => Navigator.push(context,
        MaterialPageRoute(builder: (_) => UserProfileScreen(uid: p.uid)));
    if (_tab == 1) {
      return ProfileTile(
        profile: p,
        onTap: open,
        trailing: _btn('Cancel', busy, AppColors.error, outlined: true,
            onTap: () => _run(p.uid, () => _social.removeConnection(p.uid),
                'Request cancelled')),
      );
    }
    return ProfileTile(
      profile: p,
      onTap: open,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _iconBtn(Icons.close_rounded, 'Reject', AppColors.error, busy,
            () => _run(p.uid, () => _social.removeConnection(p.uid),
                'Request rejected')),
        const SizedBox(width: 6),
        _iconBtn(Icons.check_rounded, 'Accept', AppColors.success, busy,
            () => _run(p.uid, () => _social.acceptRequest(p.uid),
                'Connected with ${p.name}')),
      ]),
    );
  }

  Widget _iconBtn(IconData icon, String label, Color color, bool busy,
          VoidCallback onTap) =>
      Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: Material(
            color: color.withValues(alpha: 0.18),
            shape: CircleBorder(side: BorderSide(color: color, width: 1.4)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: busy ? null : onTap,
              child: SizedBox(
                  width: 42, height: 42, child: Icon(icon, color: color)),
            ),
          ),
        ),
      );

  Widget _btn(String label, bool busy, Color color,
          {bool outlined = false, required VoidCallback onTap}) =>
      SizedBox(
        height: 36,
        child: OutlinedButton(
          onPressed: busy ? null : onTap,
          style: OutlinedButton.styleFrom(
              foregroundColor: color,
              side: BorderSide(color: color),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12))),
          child: Text(label, style: poppins(12.5, weight: FontWeight.w700)),
        ),
      );
}
