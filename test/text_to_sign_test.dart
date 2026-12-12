import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/text_to_sign_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const svc = TextToSignService();

  test('normalize strips punctuation, keeps Urdu', () {
    expect(TextToSignService.normalize('Hello!!'), 'hello');
    expect(TextToSignService.normalize('کیا؟'), 'کیا');
  });

  test('unknown English word is fingerspelled', () async {
    final steps = await svc.translate('qzx');
    expect(steps.single, isA<FingerSpellStep>());
    final spell = steps.single as FingerSpellStep;
    expect(spell.letters.map((l) => l.asset),
        ['assets/signs/q.png', 'assets/signs/z.png', 'assets/signs/x.png']);
  });

  test('Urdu letters map to PSL images', () async {
    final steps = await svc.translate('زظ');
    final spell = steps.firstWhere((s) => s is FingerSpellStep) as FingerSpellStep;
    expect(spell.letters.first.asset, 'assets/signs/zay.png');
  });

  test('known word becomes an animated demo, every word gets a step', () async {
    final steps = await svc.translate('thank you qzx');
    expect(steps.length, 2);
    expect(steps.first, isA<WordSignStep>());
    expect(steps.last, isA<FingerSpellStep>());
  });
}
