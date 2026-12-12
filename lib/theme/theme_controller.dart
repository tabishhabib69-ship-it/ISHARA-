import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_colors.dart';

/// Single source of truth for light/dark. Lives in its own file so every
/// screen shares exactly one notifier instance.
final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.dark);

const _prefKey = 'dark_mode';

/// Loads the saved choice (dark by default). Call once at start-up.
Future<void> loadThemeMode() async {
  final prefs = await SharedPreferences.getInstance();
  final dark = prefs.getBool(_prefKey) ?? true;
  AppColors.dark = dark;
  themeModeNotifier.value = dark ? ThemeMode.dark : ThemeMode.light;
}

/// Switches light/dark and remembers the choice.
Future<void> setThemeMode(ThemeMode mode) async {
  AppColors.dark = mode == ThemeMode.dark;
  themeModeNotifier.value = mode;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_prefKey, mode == ThemeMode.dark);
}
