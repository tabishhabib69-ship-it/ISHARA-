import '../../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';

import '../../screens/camera_translate_screen.dart';
import '../../theme/app_colors.dart';
import 'common.dart';

/// Result of the gesture preview sheet.
class GestureDraft {
  final String text;
  final bool signAgain;
  const GestureDraft.send(this.text) : signAgain = false;
  const GestureDraft.retry()
      : text = '',
        signAgain = true;
}

/// Opens the EXISTING sign-recognition camera in pick mode (unchanged) and
/// returns the text it produced, or null if the user backed out.
Future<String?> captureSignedText(BuildContext context) async {
  final text = await Navigator.push<String>(
    context,
    MaterialPageRoute(
        builder: (_) => const CameraTranslateScreen(pickMode: true)),
  );
  final t = text?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// Full gesture → preview → edit → confirm loop. Returns the final text the
/// user approved, or null. Nothing is ever sent without this confirmation.
Future<String?> signAndConfirm(BuildContext context,
    {required String recipientName}) async {
  while (true) {
    if (!context.mounted) return null;
    final signed = await captureSignedText(context);
    if (signed == null) return null;
    if (!context.mounted) return null;
    final draft = await showGesturePreviewSheet(context,
        text: signed, recipientName: recipientName);
    if (draft == null) return null;
    if (!draft.signAgain) return draft.text;
  }
}

/// Shows the recognised text in a large editable box. The user can fix
/// mistakes, sign again, or cancel — and must tap Send to confirm.
Future<GestureDraft?> showGesturePreviewSheet(BuildContext context,
    {required String text, required String recipientName, bool allowRetry = true}) {
  return showModalBottomSheet<GestureDraft>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _GesturePreview(
        text: text, recipientName: recipientName, allowRetry: allowRetry),
  );
}

class _GesturePreview extends StatefulWidget {
  final String text;
  final String recipientName;
  final bool allowRetry;
  const _GesturePreview(
      {required this.text, required this.recipientName, required this.allowRetry});

  @override
  State<_GesturePreview> createState() => _GesturePreviewState();
}

class _GesturePreviewState extends State<_GesturePreview> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.text);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tc = titleColor(isDark);
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1B2236) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.secondary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.front_hand_rounded,
                      color: AppColors.secondary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Check your signed message',
                          style: poppins(17,
                              weight: FontWeight.w700, color: tc)),
                      Text('To ${widget.recipientName} · edit anything before sending',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: poppins(12.5, color: subColor(isDark))),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.midnight : AppColors.background,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: AppColors.secondary.withValues(alpha: 0.5),
                      width: 1.5),
                ),
                child: TextField(
                  controller: _ctrl,
                  autofocus: false,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 4000,
                  onChanged: (_) => setState(() {}),
                  style: poppins(20,
                      weight: FontWeight.w700, color: tc, height: 1.4),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                    contentPadding: const EdgeInsets.all(16),
                    hintText: tl('Recognised text appears here'),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                if (widget.allowRetry) ...[
                  Expanded(
                    child: PrimaryButton(
                      label: 'Sign again',
                      icon: Icons.replay_rounded,
                      outlined: true,
                      color: AppColors.secondary,
                      onPressed: () =>
                          Navigator.pop(context, const GestureDraft.retry()),
                    ),
                  ),
                  const SizedBox(width: 10),
                ] else ...[
                  Expanded(
                    child: PrimaryButton(
                      label: 'Cancel',
                      outlined: true,
                      color: AppColors.textLight,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: PrimaryButton(
                    label: 'Send',
                    icon: Icons.send_rounded,
                    onPressed: _ctrl.text.trim().isEmpty
                        ? null
                        : () => Navigator.pop(
                            context, GestureDraft.send(_ctrl.text.trim())),
                  ),
                ),
              ]),
              if (widget.allowRetry)
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('Discard',
                        style: poppins(13,
                            weight: FontWeight.w600,
                            color: subColor(isDark))),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
