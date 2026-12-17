import 'dart:io';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_lang.dart';
import '../theme/app_colors.dart';
import '../core/prefs_keys.dart';
import '../core/repositories/auth_repository.dart';
import '../core/repositories/auth_repository_impl.dart';
import '../widgets/settings_widgets.dart';
import '../widgets/custom_error_ui.dart';
import '../theme/theme_controller.dart';
import 'loginpage.dart';
import 'edit_profile_screen.dart';
import 'privacy_security_screen.dart';
import 'notifications_screen.dart';
import 'help_support_screen.dart';
import 'about_signora_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _saveHistory = true;
  String? _localPhotoPath;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(PrefsKeys.localPhotoPath);
    if (!mounted) return;
    setState(() {
      _saveHistory = prefs.getBool(PrefsKeys.saveHistory) ?? true;
      if (path != null && File(path).existsSync()) _localPhotoPath = path;
    });
  }

  Future<void> _setBool(String key, bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, val);
  }

  Future<void> _openEditProfile() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
    if (changed == true && mounted) {
      // Refresh avatar (it may have changed) and rebuild header.
      await _loadState();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4, bottom: 4),
              child: Text(
                tr('Profile', 'پروفائل'),
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: kSettingsTitle(isDark),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _buildProfileCard(isDark),

            // Preferences
            SettingsSection(
              header: tr('Preferences', 'ترجیحات'),
              children: [
                SettingsSwitchTile(
                  icon: Icons.storage_rounded,
                  iconColor: AppColors.primary,
                  title: tr('Save History', 'ہسٹری محفوظ کریں'),
                  value: _saveHistory,
                  onChanged: (v) {
                    setState(() => _saveHistory = v);
                    _setBool(PrefsKeys.saveHistory, v);
                  },
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: urduNotifier,
                  builder: (_, urdu, __) => SettingsSwitchTile(
                    icon: Icons.language_rounded,
                    iconColor: AppColors.primary,
                    title: urdu ? 'اردو زبان' : 'Urdu Language (اردو)',
                    subtitle: urdu
                        ? 'انگریزی پر واپس جانے کے لیے بند کریں'
                        : 'Show the app in Urdu',
                    value: urdu,
                    onChanged: (v) => setAppUrdu(v),
                  ),
                ),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: themeModeNotifier,
                  builder: (_, mode, __) => SettingsSwitchTile(
                    icon: Icons.dark_mode_outlined,
                    iconColor: AppColors.primary,
                    title: tr('Dark Mode', 'ڈارک موڈ'),
                    value: mode == ThemeMode.dark,
                    onChanged: (v) => setThemeMode(v ? ThemeMode.dark : ThemeMode.light),
                  ),
                ),
              ],
            ),

            // Account
            SettingsSection(
              header: tr('Account', 'اکاؤنٹ'),
              children: [
                SettingsTile(
                  icon: Icons.edit_outlined,
                  iconColor: AppColors.primary,
                  title: tr('Edit Profile', 'پروفائل میں ترمیم'),
                  onTap: _openEditProfile,
                ),
                SettingsTile(
                  icon: Icons.lock_outline_rounded,
                  iconColor: AppColors.primary,
                  title: tr('Privacy & Security', 'پرائیویسی اور سیکیورٹی'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const PrivacySecurityScreen())),
                ),
                SettingsTile(
                  icon: Icons.notifications_active_outlined,
                  iconColor: AppColors.primary,
                  title: tr('Notifications', 'اطلاعات'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const NotificationsScreen())),
                ),
              ],
            ),

            // Support & About
            SettingsSection(
              header: tr('Support & About', 'مدد اور معلومات'),
              children: [
                SettingsTile(
                  icon: Icons.help_outline_rounded,
                  iconColor: AppColors.primary,
                  title: tr('Help & Support', 'مدد اور سپورٹ'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const HelpSupportScreen())),
                ),
                SettingsTile(
                  icon: Icons.info_outline_rounded,
                  iconColor: AppColors.primary,
                  title: tr('About Ishara', 'اشارہ کے بارے میں'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AboutSignoraScreen())),
                ),
              ],
            ),

            const SizedBox(height: 24),
            _buildSignOutButton(isDark),
            const SizedBox(height: 18),
          ],
        ),
      ),
    );
  }

  // --- Profile header card ---
  Widget _buildProfileCard(bool isDark) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnap) {
        final user = authSnap.data;
        return StreamBuilder<DocumentSnapshot>(
          stream: user != null
              ? FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .snapshots()
              : const Stream.empty(),
          builder: (context, docSnap) {
            final bool isGuest = user?.isAnonymous ?? false;

            // Read the saved profile from Firestore for ANY signed-in user
            // (including guests) so edits to name/phone actually show here.
            String? savedName;
            String? savedPhone;
            if (docSnap.hasData && docSnap.data!.exists) {
              final d = docSnap.data!.data() as Map<String, dynamic>?;
              savedName = (d?['name'] as String?)?.trim();
              savedPhone = (d?['phone'] as String?)?.trim();
            }

            // Name priority: saved name → auth displayName → Guest/default.
            String displayName;
            if (savedName != null && savedName.isNotEmpty) {
              displayName = savedName;
            } else if (isGuest) {
              displayName = 'Guest';
            } else {
              displayName = user?.displayName ?? 'Ishara User';
            }

            final email = user?.email ?? '';
            final showEmail =
                email.isNotEmpty && !email.contains('@signora.app');
            final phone = savedPhone ?? '';
            final showPhone = phone.isNotEmpty;
            // Only show the "sign up" prompt for a guest who hasn't set a name.
            final showGuestPrompt =
                isGuest && (savedName == null || savedName.isEmpty);
            final initial = displayName.trim().isNotEmpty
                ? displayName.trim()[0].toUpperCase()
                : 'S';

            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    // Gradient background — Positioned.fill so it actually
                    // paints behind the content (a bare Stack child with no
                    // size collapses to 0×0 and renders nothing).
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? [const Color(0xFF293044), const Color(0xFF10172A)]
                                : [AppColors.primary, const Color(0xFF75DCEB)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                    // Subtle sheen overlay
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.10),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.08),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                    // Content
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          // Avatar
                          GestureDetector(
                            onTap: _openEditProfile,
                            child: Stack(
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.2),
                                    border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.5),
                                        width: 2.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.15),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      )
                                    ],
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: _localPhotoPath != null
                                      ? Image.file(
                                          File(_localPhotoPath!),
                                          fit: BoxFit.cover,
                                        )
                                      : Center(
                                          child: Text(
                                            initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 28,
                                              fontWeight: FontWeight.w900,
                                              fontFamily: 'Poppins',
                                            ),
                                          ),
                                        ),
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.4),
                                          width: 1.5),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.12),
                                          blurRadius: 6,
                                        )
                                      ],
                                    ),
                                    child: const Icon(Icons.camera_alt_rounded,
                                        size: 12,
                                        color: AppColors.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          // Name + email + edit pill
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.1,
                                  ),
                                ),
                                if (showEmail) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12,
                                      color: Colors.white.withValues(alpha: 0.72),
                                    ),
                                  ),
                                ],
                                if (showPhone) ...[
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(Icons.phone_rounded,
                                          size: 12,
                                          color: Colors.white
                                              .withValues(alpha: 0.72)),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          phone,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 12,
                                            color: Colors.white
                                                .withValues(alpha: 0.72),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (showGuestPrompt) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Sign up to save your progress',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12,
                                      color: Colors.white.withValues(alpha: 0.72),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }


  Widget _buildSignOutButton(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: kSettingsCard(isDark),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _signOut,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout_rounded, color: AppColors.error, size: 20),
                SizedBox(width: 10),
                Flexible(child: Text(
                  'Sign Out',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppColors.error,
                  ), overflow: TextOverflow.ellipsis, maxLines: 2)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: kSettingsSolid(isDark),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.error, size: 22),
            SizedBox(width: 10),
            Flexible(child: Text('Sign Out',
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                    fontSize: 17), overflow: TextOverflow.ellipsis, maxLines: 2)),
          ],
        ),
        content: Text(
          'Are you sure you want to sign out of your account?',
          style: TextStyle(
              fontFamily: 'Poppins', fontSize: 13, color: kSettingsSub(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style: TextStyle(
                    fontFamily: 'Poppins',
                    color: kSettingsSub(isDark),
                    fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                elevation: 0),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign Out',
                style: TextStyle(
                    fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final AuthRepository authRepo = AuthRepositoryImpl();
    final result = await authRepo.signOut();
    if (!mounted) return;
    result.fold(
      (failure) => CustomErrorUI.showSnackBar(context, failure.message),
      (_) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const loginpage()),
          (route) => false,
        );
      },
    );
  }
}
