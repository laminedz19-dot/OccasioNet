import 'package:flutter_test/flutter_test.dart';
import 'package:occasionet/core/validation/algerian_phone.dart';

void main() {
  group('AlgerianPhone.normalize', () {
    test('normalizes local mobile numbers to E.164', () {
      expect(AlgerianPhone.normalize('0555123456'), '+213555123456');
      expect(AlgerianPhone.normalize('0666123456'), '+213666123456');
      expect(AlgerianPhone.normalize('0777123456'), '+213777123456');
    });

    test('accepts an already normalized number', () {
      expect(AlgerianPhone.normalize('+213555123456'), '+213555123456');
    });

    test('ignores common visual separators', () {
      expect(AlgerianPhone.normalize('0555 12 34 56'), '+213555123456');
      expect(AlgerianPhone.normalize('0555-12-34-56'), '+213555123456');
    });

    test('rejects landlines, invalid prefixes and wrong lengths', () {
      expect(AlgerianPhone.normalize('021123456'), isNull);
      expect(AlgerianPhone.normalize('0855123456'), isNull);
      expect(AlgerianPhone.normalize('055512345'), isNull);
      expect(AlgerianPhone.normalize('+2132555123456'), isNull);
    });
  });
}
