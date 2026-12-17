import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';

class LegalSection {
  final String heading;
  final String body;
  const LegalSection(this.heading, this.body);
}

/// A reusable, scrollable document screen used for Terms of Service and the
/// Privacy Policy.
class LegalScreen extends StatelessWidget {
  final String title;
  final String lastUpdated;
  final List<LegalSection> sections;
  final String? contactLine;

  const LegalScreen({
    super.key,
    required this.title,
    required this.lastUpdated,
    required this.sections,
    this.contactLine,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: title,
      children: [
        const SizedBox(height: 2),
        Text(
          'Last updated: $lastUpdated',
          style: TextStyle(
              fontFamily: 'Poppins', fontSize: 12, color: kSettingsSub(isDark)),
        ),
        const SizedBox(height: 20),
        for (final s in sections) ...[
          Text(
            s.heading,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kSettingsTitle(isDark),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.body,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 13.5,
              height: 1.6,
              color: kSettingsSub(isDark),
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (contactLine != null) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.mail_outline_rounded,
                    color: AppColors.primary, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    contactLine!,
                    style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13,
                        height: 1.5,
                        color: kSettingsTitle(isDark)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

// --- Content definitions ---

const List<LegalSection> kTermsSections = [
  LegalSection('Acceptance',
      'By using Ishara you agree to these Terms of Service. If you do not agree, please discontinue use of the app.'),
  LegalSection('Use of Service',
      'Ishara is provided as an assistive translation tool. You may use it for personal, educational, and professional communication.'),
  LegalSection('Accounts',
      'You are responsible for maintaining the security of your account and for all activities that occur under your account.'),
  LegalSection('Acceptable Use',
      'You agree not to misuse the service to harass others, violate laws, or attempt to reverse-engineer the recognition models.'),
  LegalSection('Disclaimer',
      'Ishara provides best-effort translations and is not a substitute for a certified human interpreter in critical settings.'),
  LegalSection('Limitation of Liability',
      'To the maximum extent permitted by law, Ishara Labs is not liable for any indirect or consequential damages arising from your use of the app.'),
];

const List<LegalSection> kPrivacySections = [
  LegalSection('What We Collect',
      'Account info (name, email), app settings, and translations you choose to save. We do not collect raw video.'),
  LegalSection('Camera & On-Device Processing',
      'All sign recognition happens on your device. Camera frames are never uploaded or stored on our servers.'),
  LegalSection('How We Use Data',
      'To provide and improve the service, sync your saved phrases, and respond to support requests.'),
  LegalSection('Data Storage & Security',
      'Saved data is encrypted in transit and at rest. We follow industry best practices to protect your information.'),
  LegalSection('Your Rights',
      'You may export or delete your data at any time from Profile → Privacy & Security.'),
  LegalSection('Third Parties',
      'We use a small set of vetted services for crash reporting and analytics. No personal content is shared.'),
  LegalSection('Children\'s Privacy',
      'Ishara is suitable for all ages. We do not knowingly collect personal data from children under 13.'),
];
