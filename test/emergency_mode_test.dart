import 'package:Signora/data/emergency_phrases.dart';
import 'package:Signora/services/emergency_favorites_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('emergency phrases (offline data)', () {
    test('has the five required categories', () {
      expect(emergencyCategories.map((c) => c.en), [
        'Medical Emergency',
        'Accident',
        'Police Assistance',
        'Personal Safety',
        'General Help',
      ]);
    });

    test('every phrase has English and Urdu text and a unique id', () {
      final ids = <String>{};
      for (final c in emergencyCategories) {
        expect(c.ur.trim(), isNotEmpty);
        expect(c.phrases, isNotEmpty);
        for (final p in c.phrases) {
          expect(p.en.trim(), isNotEmpty, reason: p.id);
          // Urdu text must really be Arabic-script, not an English copy.
          expect(RegExp(r'[؀-ۿ]').hasMatch(p.ur), isTrue, reason: p.id);
          expect(ids.add(p.id), isTrue, reason: 'duplicate id ${p.id}');
        }
      }
    });

    test('findEmergencyPhrase resolves ids', () {
      final found = findEmergencyPhrase('med_ambulance');
      expect(found, isNotNull);
      expect(found!.category.id, 'medical');
      expect(findEmergencyPhrase('does_not_exist'), isNull);
    });
  });

  group('favorites', () {
    test('toggle adds, removes and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final fav = EmergencyFavoritesService.instance;
      await fav.load();
      expect(fav.isFavorite('med_ambulance'), isFalse);

      expect(await fav.toggle('med_ambulance'), isTrue);
      expect(fav.isFavorite('med_ambulance'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('signora_emergency_favorites'),
          ['med_ambulance']);

      expect(await fav.toggle('med_ambulance'), isFalse);
      expect(fav.ids, isEmpty);
    });
  });
}
