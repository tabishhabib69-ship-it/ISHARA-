import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_widgets.dart';

class _Release {
  final String version;
  final String date;
  final bool isNew;
  final List<String> changes;
  const _Release(this.version, this.date, this.changes, {this.isNew = false});
}

const List<_Release> _releases = [
  _Release(
    'v1.0.0',
    'June 9, 2026',
    [
      'Initial public release with real-time sign detection',
      'EN ↔ اردو translation switch inside the Translate card',
      'Conversation Mode (two-way speech ↔ sign)',
      'Saved Phrases, Phrasebook, and History',
    ],
    isNew: true,
  ),
  _Release(
    'v0.9.2',
    'May 24, 2026',
    [
      'Improved low-light accuracy',
      'New Sign of the Day card on Home',
      'Fixed crash when toggling flashlight rapidly',
    ],
  ),
  _Release(
    'v0.9.0',
    'May 1, 2026',
    [
      'Beta — added Numbers (0–9) to Learn',
      'Dark mode polish across all screens',
    ],
  ),
];

class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsScaffold(
      title: 'What\'s New',
      children: [
        const SizedBox(height: 6),
        for (final r in _releases) _releaseCard(r, isDark),
      ],
    );
  }

  Widget _releaseCard(_Release r, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.version,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: AppColors.primary,
                  ),
                ),
              ),
              if (r.isNew) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          color: Colors.white, size: 11),
                      SizedBox(width: 4),
                      Text('NEW',
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                              letterSpacing: 0.5,
                              color: Colors.white)),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              Text(
                r.date,
                style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12,
                    color: kSettingsSub(isDark)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final c in r.changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 10),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      c,
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13.5,
                        height: 1.45,
                        color: kSettingsTitle(isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
