import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../core/prefs_keys.dart';
import '../widgets/settings_widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _push = true;
  bool _sound = true;
  bool _practice = true;
  bool _streak = true;
  bool _updates = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _push = prefs.getBool(PrefsKeys.pushNotifications) ?? true;
      _sound = prefs.getBool(PrefsKeys.soundVibration) ?? true;
      _practice = prefs.getBool(PrefsKeys.practiceReminders) ?? true;
      _streak = prefs.getBool(PrefsKeys.streakReminders) ?? true;
      _updates = prefs.getBool(PrefsKeys.productUpdates) ?? false;
      _loaded = true;
    });
  }

  Future<void> _set(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        backgroundColor: kSettingsBg(isDark),
        appBar: AppBar(
            backgroundColor: kSettingsBg(isDark), elevation: 0),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return SettingsScaffold(
      title: 'Notifications',
      children: [
        SettingsSection(
          header: 'General',
          children: [
            SettingsSwitchTile(
              icon: Icons.notifications_active_rounded,
              iconColor: AppColors.primary,
              title: 'Push Notifications',
              value: _push,
              onChanged: (v) {
                setState(() => _push = v);
                _set(PrefsKeys.pushNotifications, v);
              },
            ),
            SettingsSwitchTile(
              icon: Icons.volume_up_rounded,
              iconColor: AppColors.primary,
              title: 'Sound & Vibration',
              value: _sound,
              onChanged: (v) {
                setState(() => _sound = v);
                _set(PrefsKeys.soundVibration, v);
              },
            ),
          ],
        ),
        SettingsSection(
          header: 'Reminders',
          children: [
            SettingsSwitchTile(
              icon: Icons.track_changes_rounded,
              iconColor: AppColors.primary,
              title: 'Practice Reminders',
              subtitle: 'Daily at 7:00 PM',
              value: _practice,
              onChanged: (v) {
                setState(() => _practice = v);
                _set(PrefsKeys.practiceReminders, v);
              },
            ),
            SettingsSwitchTile(
              icon: Icons.local_fire_department_rounded,
              iconColor: AppColors.primary,
              title: 'Streak Reminders',
              value: _streak,
              onChanged: (v) {
                setState(() => _streak = v);
                _set(PrefsKeys.streakReminders, v);
              },
            ),
          ],
        ),
        SettingsSection(
          header: 'Other',
          children: [
            SettingsSwitchTile(
              icon: Icons.campaign_rounded,
              iconColor: AppColors.primary,
              title: 'Product Updates',
              value: _updates,
              onChanged: (v) {
                setState(() => _updates = v);
                _set(PrefsKeys.productUpdates, v);
              },
            ),
          ],
        ),
      ],
    );
  }
}
