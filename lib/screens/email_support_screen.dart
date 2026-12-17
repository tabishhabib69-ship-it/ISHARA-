import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/custom_error_ui.dart';

class EmailSupportScreen extends StatefulWidget {
  const EmailSupportScreen({super.key});

  @override
  State<EmailSupportScreen> createState() => _EmailSupportScreenState();
}

class _EmailSupportScreenState extends State<EmailSupportScreen> {
  static const _supportEmail = 'teamsignora@gmail.com';
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final subject = _subjectCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    if (subject.isEmpty || message.isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Please fill in the subject and message.');
      return;
    }
    setState(() => _sending = true);
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      query:
          'subject=${Uri.encodeComponent('[Ishara] $subject')}&body=${Uri.encodeComponent(message)}',
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      setState(() => _sending = false);
      if (ok) {
        CustomErrorUI.showSnackBar(
            context, 'Opening your email app to send to $_supportEmail',
            isError: false);
        Navigator.pop(context);
      } else {
        _noEmailFallback();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      _noEmailFallback();
    }
  }

  void _noEmailFallback() {
    Clipboard.setData(const ClipboardData(text: _supportEmail));
    CustomErrorUI.showSnackBar(
        context, 'No email app found — address copied: $_supportEmail');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: 'Email Support',
      children: [
        const SizedBox(height: 4),
        Text(
          'We usually reply within 24 hours.',
          style: TextStyle(
              fontFamily: 'Poppins', fontSize: 13, color: kSettingsSub(isDark)),
        ),
        const SizedBox(height: 16),
        _emailCard(isDark),
        const SizedBox(height: 22),
        _label('Subject', isDark),
        _field(_subjectCtrl, 'What\'s this about?', isDark),
        const SizedBox(height: 18),
        _label('Message', isDark),
        _field(_messageCtrl, 'Describe how we can help…', isDark, lines: 6),
        const SizedBox(height: 24),
        _sendButton(),
      ],
    );
  }

  Widget _emailCard(bool isDark) {
    return GestureDetector(
      onTap: () {
        Clipboard.setData(const ClipboardData(text: _supportEmail));
        CustomErrorUI.showSnackBar(context, 'Email copied to clipboard.',
            isError: false);
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kSettingsCard(isDark),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.mail_outline_rounded,
                  color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_supportEmail,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: kSettingsTitle(isDark))),
                Text('Tap to copy',
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        color: kSettingsSub(isDark))),
              ],
            ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.copy_rounded, size: 18, color: kSettingsSub(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _sendButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _sending ? null : _send,
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          elevation: 0,
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.midnight, AppColors.secondary],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: _sending
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.send_rounded, color: Colors.white, size: 19),
                      SizedBox(width: 10),
                      Text('Send Email',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              fontFamily: 'Poppins')),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text, bool isDark) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: kSettingsSub(isDark),
                fontFamily: 'Poppins')),
      );

  Widget _field(TextEditingController ctrl, String hint, bool isDark,
      {int lines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: lines,
      style: TextStyle(
          fontFamily: 'Poppins', fontSize: 15, color: kSettingsTitle(isDark)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
            fontFamily: 'Poppins', color: kSettingsSub(isDark), fontSize: 14),
        filled: true,
        fillColor: kSettingsCard(isDark),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
      ),
    );
  }
}
