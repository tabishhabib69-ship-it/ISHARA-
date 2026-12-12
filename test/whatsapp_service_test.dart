import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/whatsapp_service.dart';

void main() {
  String? n(String s) => WhatsAppService.normalizeNumber(s);
  test('local PK number', () => expect(n('0300-1234567'), '923001234567'));
  test('plus intl', () => expect(n('+92 300 1234567'), '923001234567'));
  test('00 prefix', () => expect(n('0092 300 1234567'), '923001234567'));
  test('no leading zero', () => expect(n('3001234567'), '923001234567'));
  test('other country', () => expect(n('+44 7911 123456'), '447911123456'));
  test('too short', () => expect(n('123'), isNull));
  test('empty', () => expect(n(''), isNull));
  test('letters only', () => expect(n('abc'), isNull));
}
