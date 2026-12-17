import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/custom_error_ui.dart';
import 'loginpage.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Settings",
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            color: AppColors.textDark,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textDark),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Section
            const Text(
              "Account Profile",
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.grey,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 16),
            _buildSettingItem(
              icon: Icons.person_outline_rounded,
              title: "Edit Profile",
              subtitle: "Change your name, email, and photo",
              onTap: () {},
            ),
            _buildSettingItem(
              icon: Icons.lock_outline_rounded,
              title: "Security",
              subtitle: "Change password and 2FA settings",
              onTap: () {},
            ),

            const SizedBox(height: 32),

            // Preferences Section
            const Text(
              "Preferences",
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.grey,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 16),
            _buildSettingItem(
              icon: Icons.notifications_none_rounded,
              title: "Notifications",
              subtitle: "Manage app alerts and sounds",
              onTap: () {},
            ),
            _buildSettingItem(
              icon: Icons.language_rounded,
              title: "Language",
              subtitle: "Change app display language",
              onTap: () {},
            ),
            _buildSettingItem(
              icon: Icons.dark_mode_outlined,
              title: "Appearance",
              subtitle: "Dark mode and theme settings",
              onTap: () {},
            ),

            const SizedBox(height: 40),

            // SIGN OUT (MERGED + FIXED)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.1)),
              ),
              child: ListTile(
                onTap: () async {
                  await FirebaseAuth.instance.signOut();

                  if (!context.mounted) return;

                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (context) => const loginpage()),
                        (route) => false,
                  );

                  CustomErrorUI.showSnackBar(
                    context,
                    "Signed out successfully",
                    isError: false,
                  );
                },
                leading: const Icon(Icons.logout_rounded, color: AppColors.error),
                title: const Text(
                  "Sign Out",
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 40),

            const Center(
              child: Text(
                "Ishara v1.0.0",
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 12,
                  color: AppColors.grey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.primary, size: 24),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            color: AppColors.textDark,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 12,
            color: AppColors.grey.withValues(alpha: 0.8),
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded,
            color: AppColors.grey, size: 16),
      ),
    );
  }
}