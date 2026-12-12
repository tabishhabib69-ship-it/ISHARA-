import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/sentence_service.dart';

void main() {
  test('english gets capital + full stop', () {
    expect(SentenceService.ruleBased('  i   go school '), 'I go school.');
  });
  test('english question', () {
    expect(SentenceService.ruleBased('where school'), 'Where school?');
  });
  test('existing punctuation kept', () {
    expect(SentenceService.ruleBased('Thank you.'), 'Thank you.');
  });
  test('urdu gets urdu full stop', () {
    expect(SentenceService.ruleBased('میں سکول جانا'), 'میں سکول جانا۔');
  });
  test('urdu question mark', () {
    expect(SentenceService.ruleBased('کہاں سکول'), 'کہاں سکول؟');
  });
  test('empty stays empty', () {
    expect(SentenceService.ruleBased('   '), '');
  });
}
