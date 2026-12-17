import 'dart:io';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../core/prefs_keys.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/custom_error_ui.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  String _email = '';
  String? _localPhotoPath;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(PrefsKeys.localPhotoPath);
    String name = user?.displayName ?? '';
    String phone = '';
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists) {
          final d = doc.data();
          name = (d?['name'] as String?) ?? name;
          phone = (d?['phone'] as String?) ?? '';
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _nameCtrl.text = name;
      _phoneCtrl.text = phone;
      _email = user?.email ?? '';
      if (path != null && File(path).existsSync()) _localPhotoPath = path;
      _loading = false;
    });
  }

  String get _initial {
    final n = _nameCtrl.text.trim();
    if (n.isNotEmpty) return n[0].toUpperCase();
    if (_email.isNotEmpty) return _email[0].toUpperCase();
    return 'S';
  }

  Future<void> _pickPhoto() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: kSettingsSolid(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded,
                  color: AppColors.primary),
              title: Text('Choose from gallery',
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      color: kSettingsTitle(isDark))),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded,
                  color: AppColors.secondary),
              title: Text('Take a photo',
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      color: kSettingsTitle(isDark))),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(
        source: source, maxWidth: 512, maxHeight: 512, imageQuality: 80);
    if (file == null || !mounted) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final dest =
          '${dir.path}/profile_${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final saved = await File(file.path).copy(dest);
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getString(PrefsKeys.localPhotoPath);
      if (old != null && old != saved.path) {
        try {
          final f = File(old);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
      await prefs.setString(PrefsKeys.localPhotoPath, saved.path);
      if (mounted) setState(() => _localPhotoPath = saved.path);
    } catch (_) {
      if (mounted) CustomErrorUI.showSnackBar(context, 'Could not save photo.');
    }
  }

  Future<void> _save() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Please enter your name.');
      return;
    }
    setState(() => _saving = true);
    try {
      await user.updateDisplayName(name);
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'name': name,
        'phone': _phoneCtrl.text.trim(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      CustomErrorUI.showSnackBar(context, 'Profile updated!', isError: false);
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        CustomErrorUI.showSnackBar(context, 'Failed to update profile.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_loading) {
      return Scaffold(
        backgroundColor: kSettingsBg(isDark),
        appBar: AppBar(
          backgroundColor: kSettingsBg(isDark),
          elevation: 0,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return SettingsScaffold(
      title: 'Edit Profile',
      children: [
        const SizedBox(height: 8),
        Center(child: _buildAvatar(isDark)),
        const SizedBox(height: 28),
        _label('Full Name', isDark),
        _field(_nameCtrl, 'Your name', isDark,
            onChanged: (_) => setState(() {})),
        const SizedBox(height: 18),
        _label('Email', isDark),
        _field(
          TextEditingController(text: _email),
          'Email',
          isDark,
          enabled: false,
          helper: 'Email is linked to your login and can\'t be changed here.',
        ),
        const SizedBox(height: 18),
        _label('Phone (optional)', isDark),
        _field(_phoneCtrl, '+92 300 1234567', isDark,
            keyboardType: TextInputType.phone),
        const SizedBox(height: 36),
        _saveButton(),
      ],
    );
  }

  Widget _buildAvatar(bool isDark) {
    return GestureDetector(
      onTap: _pickPhoto,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: _localPhotoPath != null
                ? Image.file(File(_localPhotoPath!), fit: BoxFit.cover)
                : Center(
                    child: Text(
                      _initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Poppins',
                      ),
                    ),
                  ),
          ),
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: kSettingsBg(isDark), width: 3),
              ),
              child: const Icon(Icons.camera_alt_rounded,
                  color: Colors.white, size: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text, bool isDark) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: kSettingsSub(isDark),
            fontFamily: 'Poppins',
          ),
        ),
      );

  Widget _field(
    TextEditingController ctrl,
    String hint,
    bool isDark, {
    bool enabled = true,
    TextInputType? keyboardType,
    String? helper,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: ctrl,
          enabled: enabled,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 15,
            color: enabled
                ? kSettingsTitle(isDark)
                : kSettingsSub(isDark),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
                fontFamily: 'Poppins',
                color: kSettingsSub(isDark),
                fontSize: 14),
            filled: true,
            fillColor: enabled
                ? kSettingsCard(isDark)
                : kSettingsCard(isDark).withValues(alpha: 0.5),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
        if (helper != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 6),
            child: Text(
              helper,
              style: TextStyle(
                  fontSize: 11,
                  color: kSettingsSub(isDark),
                  fontFamily: 'Poppins'),
            ),
          ),
      ],
    );
  }

  Widget _saveButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _saving ? null : _save,
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          elevation: 0,
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text(
                    'Save Changes',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      fontFamily: 'Poppins',
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
