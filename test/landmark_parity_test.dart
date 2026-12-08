// Checks that the app's feature extractor matches the Python one used for
// training (ml/features.py). Regenerate the fixture with:
//   ml\.venv\Scripts\python ml\make_parity_fixture.py
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/landmark_processor.dart';

void main() {
  test('Dart features match Python training features', () {
    final data = jsonDecode(
            File('test/fixtures/feature_parity.json').readAsStringSync())
        as Map<String, dynamic>;
    final hands = data['landmarks'] as List;
    final expected = data['features'] as List;

    for (var h = 0; h < hands.length; h++) {
      final lms = (hands[h] as List)
          .map((p) => HandLandmark((p[0] as num).toDouble(),
              (p[1] as num).toDouble(), (p[2] as num).toDouble()))
          .toList();
      final got = LandmarkProcessor.process(lms)!;
      final want = (expected[h] as List).cast<num>();
      expect(got.length, 99);
      for (var i = 0; i < 99; i++) {
        // Python stores float32, so allow float32 rounding.
        expect(got[i], closeTo(want[i].toDouble(), 1e-4),
            reason: 'hand $h, feature $i');
      }
    }
  });
}
