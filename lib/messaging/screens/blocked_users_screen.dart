import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import '../widgets/profile_list.dart';

/// People I blocked, with Unblock.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final _social = SocialRepository.instance;
  late final Stream<List<String>> _ids = _social.watchMyBlockedIds();
  final Set<String> _busy = {};

  @override
  Widget build(BuildContext context) {
    return MessagingScaffold(
      title: 'Blocked users',
      body: ProfileIdList(
        ids: _ids,
        empty: const StateMessage(
          icon: Icons.shield_outlined,
          title: 'No blocked users',
          message: 'People you block cannot message you, follow you or '
              'send you requests.',
        ),
        builder: (_, list) => ListView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final p = list[i];
            final busy = _busy.contains(p.uid);
            return ProfileTile(
              profile: p,
              showBio: false,
              trailing: OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        setState(() => _busy.add(p.uid));
                        try {
                          await _social.unblock(p.uid);
                          if (context.mounted) {
                            CustomErrorUI.showSnackBar(
                                context, '${p.name} unblocked',
                                isError: false);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            CustomErrorUI.showSnackBar(
                                context, friendlyError(e));
                          }
                        } finally {
                          if (mounted) setState(() => _busy.remove(p.uid));
                        }
                      },
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: Text('Unblock',
                    style: poppins(12.5, weight: FontWeight.w700)),
              ),
            );
          },
        ),
      ),
    );
  }
}
