import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import 'custom_error_ui.dart';

/// Small reusable pieces of the translate screen.

/// Red debug panel showing the last native/inference error (tap to copy).
class TranslateErrorPanel extends StatelessWidget {
  const TranslateErrorPanel({super.key, required this.error});
  final String error;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.bug_report_rounded, color: AppColors.error, size: 18),
              const SizedBox(width: 8),
              const Expanded(child: Text('Full error (tap to copy)',
                  style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Poppins'))),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: error));
                  CustomErrorUI.showSnackBar(context, 'Error copied', isError: false);
                },
                child: const Icon(Icons.copy_rounded, color: AppColors.error, size: 16),
              ),
            ]),
            const SizedBox(height: 8),
            SelectableText(error,
                style: const TextStyle(color: AppColors.error, fontSize: 12, fontFamily: 'monospace', height: 1.4)),
          ],
        ),
      );
}

/// Outlined helper button (Space / Delete / Clear).
class TranslateMiniControl extends StatelessWidget {
  const TranslateMiniControl({
    super.key,
    required this.isDark,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final bool isDark;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? Colors.white70 : AppColors.darkBlue,
          side: BorderSide(color: isDark ? Colors.white24 : Colors.grey.shade300),
          padding: const EdgeInsets.symmetric(vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onTap,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 5),
            Flexible(child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
          ],
        ),
      );
}

void showAlreadySavedDialog(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? const Color(0xFF293044) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 22),
        ),
        const SizedBox(width: 12),
        Flexible(child: Text(
          'Already Saved',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: isDark ? Colors.white : const Color(0xFF141B2E),
          ), overflow: TextOverflow.ellipsis, maxLines: 2)),
      ]),
      content: Text(
        'This translation has already been saved to your history. Keep signing to add more!',
        style: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 13,
          height: 1.5,
          color: isDark ? Colors.white70 : AppColors.textLight,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text(
            'Got it',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    ),
  );
}
