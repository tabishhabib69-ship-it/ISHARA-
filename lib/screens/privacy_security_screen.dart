import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_colors.dart';
import '../core/prefs_keys.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/custom_error_ui.dart';
import '../messaging/social_repository.dart';
import 'loginpage.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _biometric = false;
  bool _saveHistory = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _biometric = prefs.getBool(PrefsKeys.biometricUnlock) ?? false;
      _saveHistory = prefs.getBool(PrefsKeys.saveHistory) ?? true;
    });
  }

  Future<void> _setBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScaffold(
      title: 'Privacy & Security',
      children: [
        SettingsSection(
          header: 'Security',
          children: [
            SettingsTile(
              icon: Icons.vpn_key_rounded,
              iconColor: AppColors.primary,
              title: 'Change Password',
              onTap: _changePassword,
            ),
            SettingsSwitchTile(
              icon: Icons.fingerprint_rounded,
              iconColor: AppColors.primary,
              title: 'Biometric Unlock',
              value: _biometric,
              onChanged: (v) {
                setState(() => _biometric = v);
                _setBool(PrefsKeys.biometricUnlock, v);
                CustomErrorUI.showSnackBar(
                  context,
                  v ? 'Biometric unlock enabled.' : 'Biometric unlock disabled.',
                  isError: false,
                );
              },
            ),
          ],
        ),
        SettingsSection(
          header: 'Data',
          children: [
            SettingsSwitchTile(
              icon: Icons.storage_rounded,
              iconColor: AppColors.primary,
              title: 'Save Translation History',
              value: _saveHistory,
              onChanged: (v) {
                setState(() => _saveHistory = v);
                _setBool(PrefsKeys.saveHistory, v);
              },
            ),
            SettingsTile(
              icon: Icons.delete_outline_rounded,
              destructive: true,
              title: 'Clear History',
              onTap: _clearHistory,
            ),
          ],
        ),
        SettingsSection(
          header: 'Permissions',
          children: [
            SettingsTile(
              icon: Icons.photo_camera_outlined,
              iconColor: AppColors.primary,
              title: 'Manage Camera Permission',
              subtitle: 'Opens system settings',
              onTap: () => openAppSettings(),
            ),
          ],
        ),
        SettingsSection(
          header: 'Danger Zone',
          children: [
            SettingsTile(
              icon: Icons.error_outline_rounded,
              destructive: true,
              title: 'Delete Account',
              onTap: _confirmDelete,
            ),
          ],
        ),
      ],
    );
  }

  // --- Clear translation history ---
  Future<void> _clearHistory() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSettingsSolid(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          const Icon(Icons.delete_outline_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Flexible(child: Text('Clear History',
              style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  color: kSettingsTitle(isDark)), overflow: TextOverflow.ellipsis, maxLines: 2)),
        ]),
        content: Text(
          'This will permanently remove all your saved translations. This cannot be undone.',
          style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              height: 1.5,
              color: kSettingsSub(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: TextStyle(
                    fontFamily: 'Poppins', color: kSettingsSub(isDark))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear',
                style: TextStyle(
                    fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final col = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('history');
      final snap = await col.get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'History cleared.', isError: false);
      }
    } catch (_) {
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'Could not clear history.');
      }
    }
  }

  // --- Change password ---
  void _changePassword() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) {
      CustomErrorUI.showSnackBar(
          context, 'Password change isn\'t available for this account.');
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool loading = false;
    String? error;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          InputDecoration deco(String label) => InputDecoration(
                labelText: label,
                labelStyle: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13,
                    color: kSettingsSub(isDark)),
                filled: true,
                fillColor: kSettingsBg(isDark),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.primary, width: 1.5)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              );
          return AlertDialog(
            backgroundColor: kSettingsSolid(isDark),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text('Change Password',
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: kSettingsTitle(isDark))),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: currentCtrl,
                    obscureText: true,
                    style: TextStyle(color: kSettingsTitle(isDark)),
                    decoration: deco('Current password')),
                const SizedBox(height: 12),
                TextField(
                    controller: newCtrl,
                    obscureText: true,
                    style: TextStyle(color: kSettingsTitle(isDark)),
                    decoration: deco('New password')),
                const SizedBox(height: 12),
                TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    style: TextStyle(color: kSettingsTitle(isDark)),
                    decoration: deco('Confirm new password')),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!,
                      style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 12,
                          fontFamily: 'Poppins')),
                ],
              ]),
            ),
            actions: [
              TextButton(
                onPressed: loading
                    ? null
                    : () {
                        currentCtrl.dispose();
                        newCtrl.dispose();
                        confirmCtrl.dispose();
                        Navigator.pop(ctx);
                      },
                child: Text('Cancel',
                    style: TextStyle(
                        fontFamily: 'Poppins', color: kSettingsSub(isDark))),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                onPressed: loading
                    ? null
                    : () async {
                        final cur = currentCtrl.text.trim();
                        final np = newCtrl.text.trim();
                        final cp = confirmCtrl.text.trim();
                        if (cur.isEmpty || np.isEmpty || cp.isEmpty) {
                          setS(() => error = 'All fields are required.');
                          return;
                        }
                        if (np.length < 6) {
                          setS(() =>
                              error = 'New password must be at least 6 characters.');
                          return;
                        }
                        if (np != cp) {
                          setS(() => error = 'Passwords do not match.');
                          return;
                        }
                        setS(() {
                          loading = true;
                          error = null;
                        });
                        try {
                          final cred = EmailAuthProvider.credential(
                              email: user.email!, password: cur);
                          await user.reauthenticateWithCredential(cred);
                          await user.updatePassword(np);
                          currentCtrl.dispose();
                          newCtrl.dispose();
                          confirmCtrl.dispose();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            CustomErrorUI.showSnackBar(
                                context, 'Password changed successfully!',
                                isError: false);
                          }
                        } on FirebaseAuthException catch (e) {
                          String msg = 'Something went wrong.';
                          if (e.code == 'wrong-password' ||
                              e.code == 'invalid-credential') {
                            msg = 'Current password is incorrect.';
                          } else if (e.code == 'weak-password') {
                            msg = 'New password is too weak.';
                          } else if (e.code == 'too-many-requests') {
                            msg = 'Too many attempts. Try again later.';
                          }
                          setS(() {
                            loading = false;
                            error = msg;
                          });
                        }
                      },
                child: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Update',
                        style: TextStyle(
                            fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- Delete account ---
  Future<void> _confirmDelete() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSettingsSolid(isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.error),
          SizedBox(width: 8),
          Flexible(child: Text('Delete Account',
              style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.bold,
                  color: AppColors.error), overflow: TextOverflow.ellipsis, maxLines: 2)),
        ]),
        content: Text(
          'This will permanently delete your account and all your data. This action cannot be undone.',
          style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13,
              height: 1.5,
              color: kSettingsSub(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: TextStyle(
                    fontFamily: 'Poppins', color: kSettingsSub(isDark))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(
                    fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    // Remove the public messaging profile, follows and connections first.
    try {
      await SocialRepository.instance.deleteMyFootprint();
    } catch (_) {}
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .delete();
    } catch (_) {}
    try {
      await user.delete();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const loginpage()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'requires-recent-login') {
        CustomErrorUI.showSnackBar(context,
            'Please sign out and sign back in, then try deleting again.');
      } else {
        CustomErrorUI.showSnackBar(
            context, 'Failed to delete account. Please try again.');
      }
    }
  }
}
