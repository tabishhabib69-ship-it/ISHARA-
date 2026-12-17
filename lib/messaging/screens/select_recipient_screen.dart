import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../../widgets/glass.dart';
import '../chat_repository.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import '../widgets/gesture_compose.dart';
import '../widgets/profile_list.dart';
import 'chat_screen.dart';
import 'messaging_entry.dart';

/// Share text produced on the standalone sign-recognition screen with one of
/// my accepted connections. The user reviews/edits the text before sending.
class SelectRecipientScreen extends StatefulWidget {
  final String text;
  const SelectRecipientScreen({super.key, required this.text});

  /// Opens the picker, first making sure messaging is set up.
  static Future<void> open(BuildContext context, String text) async {
    if (!await ensureMessagingReady(context)) return;
    if (!context.mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => SelectRecipientScreen(text: text)));
  }

  @override
  State<SelectRecipientScreen> createState() => _SelectRecipientScreenState();
}

class _SelectRecipientScreenState extends State<SelectRecipientScreen> {
  final _social = SocialRepository.instance;
  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  final _search = TextEditingController();
  String _q = '';
  bool _sending = false;

  late final Stream<List<String>> _ids = _social.watchMyConnections().map(
      (l) => l.where((c) => c.accepted).map((c) => c.otherOf(_me)).toList());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pick(SocialProfile p) async {
    if (_sending) return;
    final draft = await showGesturePreviewSheet(context,
        text: widget.text, recipientName: p.name, allowRetry: false);
    if (draft == null || draft.text.isEmpty || !mounted) return;
    setState(() => _sending = true);
    try {
      final convId = await ChatRepository.instance.ensureConversation(p.uid);
      // Don't block on server confirmation (offline sends are queued).
      ChatRepository.instance
          .sendMessage(
              convId: convId,
              other: p.uid,
              text: draft.text,
              source: 'gesture')
          .catchError((_) {});
      if (!mounted) return;
      CustomErrorUI.showSnackBar(context, 'Sent to ${p.name}', isError: false);
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => ChatScreen(otherUid: p.uid)));
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        CustomErrorUI.showSnackBar(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MessagingScaffold(
      title: 'Send to…',
      subtitle: 'Choose a connection',
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: GlassCard(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.front_hand_rounded,
                  color: AppColors.secondary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.text,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: poppins(16,
                        weight: FontWeight.w700,
                        color: titleColor(isDark),
                        height: 1.4)),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SearchField(
            controller: _search,
            hint: 'Search connections',
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
        ),
        if (_sending) const LinearProgressIndicator(color: AppColors.primary),
        Expanded(
          child: ProfileIdList(
            ids: _ids,
            where: (p) =>
                _q.isEmpty ||
                p.name.toLowerCase().contains(_q) ||
                p.username.contains(_q),
            empty: StateMessage(
              icon: Icons.diversity_3_rounded,
              title: _q.isEmpty ? 'No connections yet' : 'No match',
              message: _q.isEmpty
                  ? 'You can send signed messages to people who accepted '
                      'your connection request.'
                  : null,
            ),
            builder: (_, list) => ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: list.length,
              itemBuilder: (_, i) => ProfileTile(
                profile: list[i],
                showBio: false,
                onTap: () => _pick(list[i]),
                trailing: const Icon(Icons.send_rounded,
                    color: AppColors.primary),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
