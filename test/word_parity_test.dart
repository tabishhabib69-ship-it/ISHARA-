import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/word_features.dart';

/// The word models were trained on features from ml/words_features.py; the
/// app computes them with WordFeatures. They must match number for number.
void main() {
  final fixture = jsonDecode(
      File('test/fixtures/word_feature_parity.json').readAsStringSync()) as Map<String, dynamic>;

  for (final (i, c) in (fixture['cases'] as List<dynamic>).indexed) {
    final m = c as Map<String, dynamic>;
    test('word features case $i (${m['n_hands']} hand)', () {
      final clip = (m['clip'] as List<dynamic>).map((f) {
        return (f as List<dynamic>).map((h) {
          if (h == null) return null;
          return (h as List<dynamic>)
              .map((p) => (p as List<dynamic>).map((v) => (v as num).toDouble()).toList())
              .toList();
        }).toList();
      }).toList();
      final got = WordFeatures.extract(clip, m['n_hands'] as int);
      final want = (m['features'] as List<dynamic>).map((v) => (v as num).toDouble()).toList();
      expect(got.length, want.length);
      for (var k = 0; k < want.length; k++) {
        expect(got[k], closeTo(want[k], 1e-4), reason: 'value $k');
      }
    });
  }
}
