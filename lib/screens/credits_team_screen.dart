import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';

class _Member {
  final String initials;
  final String name;
  final String role;
  const _Member(this.initials, this.name, this.role);
}

const List<_Member> _team = [
  _Member('HR', 'Hamza Riaz Khan', 'Founder, Model Architecture & Lead Developer'),
  _Member('NR', 'Numa Rahim', 'Firebase Integration'),
  _Member('AM', 'Alishba Majeed', 'Accessibility & Design'),
  _Member('TK', 'Talha Khan', 'QA Testing & Optimization'),
];

const List<String> _builtWith = [
  'MediaPipe',
  'TensorFlow Lite',
  'Flutter',
  'Google TTS',
  'Python',
  'Figma',
  'Firebase',
  'OpenCV',
  'Plus Jakarta Sans',
  'Lucide Icons',
];

class CreditsTeamScreen extends StatelessWidget {
  const CreditsTeamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: 'Credits & Team',
      children: [
        const SizedBox(height: 4),
        Text(
          'Built with care by a small team that believes communication should be accessible to everyone.',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 14,
            height: 1.55,
            color: kSettingsSub(isDark),
          ),
        ),
        const SizedBox(height: 24),
        _groupLabel('Team', isDark),
        const SizedBox(height: 12),
        for (final m in _team) _memberCard(m, isDark),
        const SizedBox(height: 12),
        _groupLabel('Built With', isDark),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final t in _builtWith) _techChip(t, isDark)],
        ),
        const SizedBox(height: 28),
        Center(
          child: Text(
            'With thanks to the Deaf and hard-of-hearing community whose guidance made Signora possible.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12.5,
              height: 1.55,
              color: kSettingsSub(isDark),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _memberCard(_Member m, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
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
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              m.initials,
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.name,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: kSettingsTitle(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  m.role,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12.5,
                    height: 1.35,
                    color: kSettingsSub(isDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _techChip(String text, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: kSettingsCard(isDark),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontWeight: FontWeight.w600,
          fontSize: 13,
          color: kSettingsTitle(isDark),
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
