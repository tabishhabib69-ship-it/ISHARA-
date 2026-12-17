import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../widgets/custom_error_ui.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import 'conversations_screen.dart';
import 'profile_setup_screen.dart';

/// Makes sure the user can use messaging: a real (non-guest) account with a
/// public profile. Walks them through profile setup on first use.
Future<bool> ensureMessagingReady(BuildContext context) async {
  if (!SocialRepository.canUseMessaging) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Create an account to chat',
            style: poppins(18, weight: FontWeight.w700)),
        content: Text(
            'Messaging needs a registered Ishara account so people can find '
            'and connect with you. Guest mode can\'t send messages.\n\n'
            'Sign out from Profile and sign up to start chatting.',
            style: poppins(14, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
    return false;
  }
  try {
    final profile = await SocialRepository.instance.myProfile();
    if (profile != null) return true;
  } catch (e) {
    if (context.mounted) {
      CustomErrorUI.showSnackBar(context, friendlyError(e));
    }
    return false;
  }
  if (!context.mounted) return false;
  final created = await Navigator.push<bool>(context,
      MaterialPageRoute(builder: (_) => const ProfileSetupScreen()));
  return created == true;
}

/// Entry point used by the Home screen.
Future<void> openMessaging(BuildContext context) async {
  if (!await ensureMessagingReady(context)) return;
  if (!context.mounted) return;
  await Navigator.push(context,
      MaterialPageRoute(builder: (_) => const ConversationsScreen()));
}
