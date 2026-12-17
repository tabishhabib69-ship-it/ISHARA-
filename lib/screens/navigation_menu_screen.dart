import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_colors.dart';
import 'main_navigation.dart';
import 'loginpage.dart';
import 'Signuppage.dart';
import '../core/repositories/auth_repository_impl.dart';
import '../widgets/custom_error_ui.dart';
import '../core/repositories/auth_repository.dart';

class NavigationMenuScreen extends StatefulWidget {
  const NavigationMenuScreen({super.key});

  @override
  State<NavigationMenuScreen> createState() => _NavigationMenuScreenState();
}

class _NavigationMenuScreenState extends State<NavigationMenuScreen> {
  void _navigateToTab(int index) {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => MainNavigation(initialIndex: index)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF10172A) : AppColors.background;
    final cardBg = isDark ? const Color(0xFF293044) : Colors.white;
    final textColor = isDark ? Colors.white : AppColors.darkBlue;
    final subColor = isDark ? Colors.white60 : AppColors.textLight;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: cardBg,
                              shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.15), blurRadius: 12, offset: const Offset(0, 4))],
                            ),
                            child: Image.asset(
                              'assets/icons/with_sign.png',
                              height: 28,
                              width: 28,
                              errorBuilder: (ctx, err, stack) => const Icon(Icons.auto_awesome_rounded, size: 24, color: AppColors.primary),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            "Ishara",
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: textColor, letterSpacing: 0.5, fontFamily: 'Poppins'),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text("AI", style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary, fontFamily: 'Poppins')),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, size: 26, color: textColor),
                        style: IconButton.styleFrom(
                          backgroundColor: cardBg,
                          elevation: 2,
                          shadowColor: Colors.black.withValues(alpha: 0.1),
                          padding: const EdgeInsets.all(10),
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildUserBanner(isDark, cardBg, textColor),
                        const SizedBox(height: 28),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 10),
                          child: Text(
                            "Navigation",
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: subColor, letterSpacing: 0.5, fontFamily: 'Poppins'),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03), blurRadius: 20, offset: const Offset(0, 8))],
                          ),
                          child: Column(
                            children: [
                              _buildMenuTile(title: "Home", subtitle: "Main overview & dashboard", icon: Icons.home_rounded, iconColor: AppColors.primary, onTap: () => _navigateToTab(0), isDark: isDark),
                              _buildDivider(isDark),
                              _buildMenuTile(title: "Translate", subtitle: "Real-time AI camera interpretation", icon: Icons.camera_alt_rounded, iconColor: Colors.teal, badgeText: "Live", badgeColor: Colors.teal, onTap: () => _navigateToTab(1), isDark: isDark),
                              _buildDivider(isDark),
                              _buildMenuTile(title: "Translation History", subtitle: "Access stored translation sequences", icon: Icons.history_rounded, iconColor: Colors.orange, onTap: () => _navigateToTab(2), isDark: isDark),
                              _buildDivider(isDark),
                              _buildMenuTile(title: "Sign Language Learning", subtitle: "Interactive sign gesture modules", icon: Icons.school_rounded, iconColor: AppColors.accent, badgeText: "Tutorials", badgeColor: AppColors.accent, onTap: () => _navigateToTab(4), isDark: isDark),
                              _buildDivider(isDark),
                              _buildMenuTile(title: "Profile & Settings", subtitle: "Account preferences & configurations", icon: Icons.person_rounded, iconColor: AppColors.primary, onTap: () => _navigateToTab(3), isDark: isDark),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                        _buildBottomSection(isDark),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildAmbientCircle(double size, Color color) {
    return Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: color));
  }

  Widget _buildDivider(bool isDark) {
    return Divider(height: 1, indent: 56, endIndent: 16, color: isDark ? Colors.white12 : Colors.grey.withValues(alpha: 0.1));
  }

  Widget _buildMenuTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    String? badgeText,
    Color? badgeColor,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final textColor = isDark ? Colors.white : AppColors.darkBlue;
    final subColor = isDark ? Colors.white60 : AppColors.textLight;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textColor, fontFamily: 'Poppins')),
      subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: subColor, fontFamily: 'Poppins')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badgeText != null)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: badgeColor?.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
              child: Text(badgeText, style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
            ),
          Icon(Icons.chevron_right_rounded, color: isDark ? Colors.white38 : Colors.grey, size: 20),
        ],
      ),
    );
  }

  Widget _buildUserBanner(bool isDark, Color cardBg, Color textColor) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        final user = authSnapshot.data;
        if (user == null) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.button, AppColors.primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: AppColors.midnight.withValues(alpha: 0.25), blurRadius: 15, offset: const Offset(0, 6))],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                  child: const Icon(Icons.cloud_sync_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Unlock Cloud Sync", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                      SizedBox(height: 4),
                      Text("Sign in to synchronize your history & AI dictionary indices.", style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.3, fontFamily: 'Poppins')),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
          builder: (context, docSnapshot) {
            String displayName = user.displayName ?? "Ishara Interpreter";
            Map<String, dynamic>? data;
            if (docSnapshot.hasData && docSnapshot.data!.exists) {
              data = docSnapshot.data!.data() as Map<String, dynamic>?;
              displayName = (data?['name'] as String?) ?? displayName;
            }

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.1)),
                boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.05), blurRadius: 15, offset: const Offset(0, 4))],
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [Color(0xFF7567F8), Color(0xFF5646D8)]),
                        ),
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: Colors.white,
                          backgroundImage: user.photoURL != null ? NetworkImage(user.photoURL!) : null,
                          child: user.photoURL == null ? const Icon(Icons.person_rounded, color: AppColors.primary, size: 28) : null,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(color: Colors.green, shape: BoxShape.circle, border: Border.all(color: isDark ? const Color(0xFF293044) : Colors.white, width: 2)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                displayName,
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor, fontFamily: 'Poppins'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                              child: const Text("Active", style: TextStyle(color: Colors.green, fontSize: 9, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (user.email?.contains('@signora.app') ?? false)
                              ? (data?['phone'] as String? ?? 'Phone User')
                              : (user.email ?? 'user@signora.ai'),
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : AppColors.textLight, fontFamily: 'Poppins'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBottomSection(bool isDark) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final isAuth = snapshot.hasData && snapshot.data != null;

        if (!isAuth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Account Access",
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white60 : AppColors.textLight, fontFamily: 'Poppins'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupPage())),
                      child: const Text("Register", style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontFamily: 'Poppins', fontSize: 14)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const loginpage())),
                      child: const Text("Sign in", style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Poppins', fontSize: 14)),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return SizedBox(
          width: double.infinity,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              foregroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  backgroundColor: const Color(0xFF293044),
                  title: const Row(
                    children: [
                      Icon(Icons.logout_rounded, color: Colors.red, size: 22),
                      SizedBox(width: 10),
                      Flexible(child: Text("Sign Out", style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: Colors.red, fontSize: 17), overflow: TextOverflow.ellipsis, maxLines: 2)),
                    ],
                  ),
                  content: Text(
                    "Are you sure you want to sign out of your account?",
                    style: TextStyle(fontFamily: 'Poppins', fontSize: 13, color: AppColors.textLight),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text("Cancel", style: TextStyle(fontFamily: 'Poppins', color: AppColors.textLight, fontWeight: FontWeight.w600)),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text("Sign Out", style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              );
              if (confirm != true || !context.mounted) return;
              final AuthRepository authRepo = AuthRepositoryImpl();
              final result = await authRepo.signOut();
              if (!context.mounted) return;
              result.fold(
                (failure) => CustomErrorUI.showSnackBar(context, failure.message),
                (_) {
                  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const loginpage()),
                    (route) => false,
                  );
                },
              );
            },
            icon: const Icon(Icons.logout_rounded, size: 20),
            label: const Text("Sign out from device", style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        );
      },
    );
  }
}
