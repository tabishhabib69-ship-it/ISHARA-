import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';
import 'whats_new_screen.dart';
import 'credits_team_screen.dart';
import 'legal_screen.dart';
import 'rate_app_screen.dart';

class AboutSignoraScreen extends StatelessWidget {
  const AboutSignoraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: 'About Ishara',
      children: [
        const SizedBox(height: 12),
        _buildHeader(isDark),
        const SizedBox(height: 24),
        SettingsSection(
          margin: EdgeInsets.zero,
          children: [
            SettingsTile(
              icon: Icons.auto_awesome_rounded,
              title: 'What\'s New',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const WhatsNewScreen())),
            ),
            SettingsTile(
              icon: Icons.star_outline_rounded,
              title: 'Rate the App',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const RateAppScreen())),
            ),
            SettingsTile(
              icon: Icons.description_outlined,
              title: 'Terms of Service',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LegalScreen(
                    title: 'Terms of Service',
                    lastUpdated: 'June 1, 2026',
                    sections: kTermsSections,
                  ),
                ),
              ),
            ),
            SettingsTile(
              icon: Icons.shield_outlined,
              title: 'Privacy Policy',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LegalScreen(
                    title: 'Privacy Policy',
                    lastUpdated: 'June 1, 2026',
                    sections: kPrivacySections,
                    contactLine:
                        'Privacy questions? Email privacy@signora.app.',
                  ),
                ),
              ),
            ),
            SettingsTile(
              icon: Icons.groups_outlined,
              title: 'Credits & Team',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CreditsTeamScreen())),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Center(
          child: Text(
            '© 2026 Ishara Labs',
            style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                color: kSettingsSub(isDark)),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildHeader(bool isDark) {
    return Column(
      children: [
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Icon(Icons.back_hand_rounded,
              color: Colors.white, size: 44),
        ),
        const SizedBox(height: 16),
        Text(
          'Ishara',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: kSettingsTitle(isDark),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Version 1.0.0',
          style: TextStyle(
              fontFamily: 'Poppins', fontSize: 13, color: kSettingsSub(isDark)),
        ),
        const SizedBox(height: 16),
        Text(
          'Ishara bridges communication for the Deaf and hard-of-hearing community using real-time AI — making everyday conversations more accessible, in English and Urdu.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13.5,
            height: 1.6,
            color: kSettingsSub(isDark),
          ),
        ),
      ],
    );
  }
}
