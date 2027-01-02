import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  group('Validators.validatePassword (new password, backend policy)', () {
    test('accepts a password that meets every backend rule', () {
      expect(Validators.validatePassword('Sacdia2026!x'), isNull);
    });

    test('accepts 8 characters and rejects 7', () {
      expect(Validators.validatePassword('Sacdi26!'), isNull);
      expect(Validators.validatePassword('Sacd26!'), isNotNull);
    });

    test('rejects a password without a special character', () {
      // Pasaba la regla anterior y el backend lo rechazaba con 400.
      expect(Validators.validatePassword('Sacdia2026abc'), isNotNull);
    });

    test('accepts any symbol, also as the first character', () {
      // Las sugeridas por iOS llevan guiones: xxxxxx-Xxxxxx-xxxxx9.
      expect(Validators.validatePassword('dovqyx-Wuhri5-tefpac'), isNull);
      expect(Validators.validatePassword('Sacdia2026#abc'), isNull);
      expect(Validators.validatePassword('#Sacdia2026xyz'), isNull);
    });

    test('a space or an accented letter is not a symbol', () {
      expect(Validators.validatePassword('Sacdia2026 abc'), isNotNull);
      expect(Validators.validatePassword('Sacdia2026ñabc'), isNotNull);
    });

    test('rejects missing upper, lower or digit', () {
      expect(Validators.validatePassword('sacdia2026!xy'), isNotNull);
      expect(Validators.validatePassword('SACDIA2026!XY'), isNotNull);
      expect(Validators.validatePassword('SacdiaSacdia!x'), isNotNull);
    });

    test('rejects more than 128 characters', () {
      expect(Validators.validatePassword('Aa1!${'x' * 125}'), isNotNull);
    });
  });

  group('Validators.validateLoginPassword', () {
    test('only requires a value so older short passwords can still log in', () {
      expect(Validators.validateLoginPassword('Abc12345'), isNull);
      expect(Validators.validateLoginPassword(''), isNotNull);
      expect(Validators.validateLoginPassword(null), isNotNull);
    });
  });
}
