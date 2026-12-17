import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/custom_error_ui.dart';

class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({super.key});

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  static const _categories = [
    'Recognition',
    'Audio',
    'App Crash',
    'Account',
    'Other',
  ];
  int _category = 0;
  final _descCtrl = TextEditingController();
  bool _includeLogs = true;
  bool _sending = false;

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_descCtrl.text.trim().isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Please describe the issue first.');
      return;
    }
    setState(() => _sending = true);
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() => _sending = false);
    CustomErrorUI.showSnackBar(
        context, 'Thanks! Your report has been submitted.',
        isError: false);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: 'Report a Problem',
      children: [
        const SizedBox(height: 4),
        _groupLabel('Category', isDark),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _categoryChip(i, isDark),
          ),
        ),
        const SizedBox(height: 22),
        _groupLabel('Describe the issue', isDark),
        const SizedBox(height: 10),
        TextField(
          controller: _descCtrl,
          maxLines: 6,
          style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 15,
              color: kSettingsTitle(isDark)),
          decoration: InputDecoration(
            hintText: tl('What happened, and what did you expect?'),
            hintStyle: TextStyle(
                fontFamily: 'Poppins', color: kSettingsSub(isDark), fontSize: 14),
            filled: true,
            fillColor: kSettingsCard(isDark),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.5)),
          ),
        ),
        const SizedBox(height: 16),
        _attachButton(isDark),
        const SizedBox(height: 14),
        _logsTile(isDark),
        const SizedBox(height: 24),
        _submitButton(),
      ],
    );
  }

  Widget _categoryChip(int i, bool isDark) {
    final selected = _category == i;
    return GestureDetector(
      onTap: () => setState(() => _category = i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : kSettingsCard(isDark),
          borderRadius: BorderRadius.circular(20),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3))
                ]
              : [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2))
                ],
        ),
        child: Text(
          _categories[i],
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: selected ? Colors.white : kSettingsTitle(isDark),
          ),
        ),
      ),
    );
  }

  Widget _attachButton(bool isDark) {
    return GestureDetector(
      onTap: () => CustomErrorUI.showSnackBar(context, 'Attachment added.',
          isError: false),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: kSettingsCard(isDark),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3)),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.attach_file_rounded,
                size: 18, color: kSettingsTitle(isDark)),
            const SizedBox(width: 8),
            Flexible(child: Text('Attach screenshot or video',
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: kSettingsTitle(isDark)), overflow: TextOverflow.ellipsis, maxLines: 2)),
          ],
        ),
      ),
    );
  }

  Widget _logsTile(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: kSettingsCard(isDark),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Include diagnostic logs',
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                        color: kSettingsTitle(isDark))),
                const SizedBox(height: 2),
                Text('Helps us debug faster',
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        color: kSettingsSub(isDark))),
              ],
            ),
          ),
          Switch.adaptive(
            value: _includeLogs,
            onChanged: (v) => setState(() => _includeLogs = v),
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _submitButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _sending ? null : _submit,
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
                      Text('Submit Report',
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

  Widget _groupLabel(String text, bool isDark) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Text(text.toUpperCase(),
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: kSettingsSub(isDark),
                fontFamily: 'Poppins')),
      );
}
