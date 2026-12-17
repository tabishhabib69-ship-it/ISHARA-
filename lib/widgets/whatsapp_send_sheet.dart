import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import '../services/instagram_service.dart';
import '../services/whatsapp_service.dart';
import '../theme/app_colors.dart';
import 'custom_error_ui.dart';

/// Bottom sheet: pick how to send [text] on WhatsApp — to a typed number, or
/// by choosing the contact inside WhatsApp.
Future<void> showWhatsAppSendSheet(BuildContext context, String text) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WhatsAppSheet(text: text),
  );
}

class _WhatsAppSheet extends StatefulWidget {
  const _WhatsAppSheet({required this.text});
  final String text;
  @override
  State<_WhatsAppSheet> createState() => _WhatsAppSheetState();
}

class _WhatsAppSheetState extends State<_WhatsAppSheet> {
  static const _wa = Color(0xFF25D366);
  final _service = const WhatsAppService();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = context;
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } on WhatsAppException catch (e) {
      if (messenger.mounted) CustomErrorUI.showSnackBar(messenger, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : AppColors.darkBlue;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1B2236) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text('Send message',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: fg, fontFamily: 'Poppins')),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _wa.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(widget.text,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: fg, fontFamily: 'Poppins')),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _wa,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Send on WhatsApp',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                onPressed: _busy ? null : () => _run(() => _service.sendViaContactPicker(widget.text)),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC13584),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.camera_alt_rounded, size: 18),
                label: const Text('Send on Instagram',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          // Instagram ignores shared text, so copy it: paste in the chat.
                          await Clipboard.setData(ClipboardData(text: widget.text));
                          final ok = await InstagramService.shareText(widget.text);
                          if (!ok) throw WhatsAppException('Instagram is not installed on this phone.');
                        }),
              ),
            ),
            const SizedBox(height: 10),
            Text('WhatsApp opens with the message ready. On Instagram the message is copied: open a chat and paste it.',
                style: TextStyle(fontSize: 11, color: AppColors.textLight.withValues(alpha: 0.8), fontFamily: 'Poppins')),
          ]),
        ),
      ),
    );
  }
}
