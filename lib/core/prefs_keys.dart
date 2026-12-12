/// Central list of SharedPreferences keys so toggles persist consistently
/// across the Profile screen and its sub-screens.
class PrefsKeys {
  // Preferences
  static const saveHistory = 'signora_save_history';
  static const darkMode = 'isDarkMode';
  static const notifications = 'signora_notifications';

  // Privacy & Security
  static const biometricUnlock = 'signora_biometric_unlock';

  // Notifications sub-toggles
  static const pushNotifications = 'signora_push_notifications';
  static const soundVibration = 'signora_sound_vibration';
  static const practiceReminders = 'signora_practice_reminders';
  static const streakReminders = 'signora_streak_reminders';
  static const productUpdates = 'signora_product_updates';

  // Emergency Mode
  static const emergencyFavorites = 'signora_emergency_favorites';

  // Profile
  static const localPhotoPath = 'signora_local_photo_path';
}
