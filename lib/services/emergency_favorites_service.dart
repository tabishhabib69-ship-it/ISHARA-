import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/prefs_keys.dart';

/// Favorite emergency phrases, stored on the phone (SharedPreferences) so they
/// work offline and need no account.
class EmergencyFavoritesService extends ChangeNotifier {
  EmergencyFavoritesService._();
  static final EmergencyFavoritesService instance = EmergencyFavoritesService._();

  final List<String> _ids = [];
  bool _loaded = false;

  /// Favorite phrase ids, oldest first.
  List<String> get ids => List.unmodifiable(_ids);
  bool isFavorite(String id) => _ids.contains(id);

  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids
        ..clear()
        ..addAll(prefs.getStringList(PrefsKeys.emergencyFavorites) ?? const []);
      _loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('EmergencyFavoritesService.load: $e');
    }
  }

  /// Adds or removes [id]. Returns true if it is now a favorite.
  Future<bool> toggle(String id) async {
    final nowFavorite = !_ids.contains(id);
    if (nowFavorite) {
      _ids.add(id);
    } else {
      _ids.remove(id);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(PrefsKeys.emergencyFavorites, _ids);
    } catch (e) {
      debugPrint('EmergencyFavoritesService.toggle: $e');
    }
    return nowFavorite;
  }
}
