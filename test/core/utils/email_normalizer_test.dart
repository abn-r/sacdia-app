import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/email_normalizer.dart';

void main() {
  group('normalizeEmail', () {
    test('lowercases and trims', () {
      expect(normalizeEmail('  Director-Club@SACDIA.com '),
          'director-club@sacdia.com');
    });
  });

  group('normalizeLoginIdentifier', () {
    test('lowercases a mixed-case email', () {
      expect(normalizeLoginIdentifier('Director-Club@SACDIA.com'),
          'director-club@sacdia.com');
    });

    test('trims surrounding spaces', () {
      expect(
          normalizeLoginIdentifier('  Ana@Example.COM  '), 'ana@example.com');
    });

    test('leaves a handle untouched apart from trimming', () {
      expect(normalizeLoginIdentifier('  Ana-7KQ4M9 '), 'Ana-7KQ4M9');
    });
  });
}
