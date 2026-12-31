import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/phone_input_formatter.dart';

void main() {
  String format(String text) => const PhoneInputFormatter()
      .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
      .text;

  test('spaces and dashes do not use up the ten digits', () {
    expect(format('55 1234 5678'), '5512345678');
    expect(format('(55) 1234-5678'), '5512345678');
  });

  test('a pasted country code does not push out the last digits', () {
    expect(format('+52 55 1234 5678'), '5512345678');
  });

  test('typing past ten digits keeps the first ones', () {
    expect(format('55123456789'), '5512345678');
  });
}
