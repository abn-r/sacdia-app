import 'package:flutter/services.dart';

/// Keeps the 10 digits of a Mexican phone while it is typed or pasted.
///
/// Spaces, dashes and parentheses are dropped before counting ("55 1234 5678"
/// is a whole number), and a pasted country code ("+52 55 1234 5678") does not
/// push out the last digits.
class PhoneInputFormatter extends TextInputFormatter {
  const PhoneInputFormatter();

  static const int digits = 10;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final onlyDigits = raw.replaceAll(RegExp(r'\D'), '');
    if (raw == onlyDigits && onlyDigits.length <= digits) return newValue;
    final hasCountryCode =
        raw.trimLeft().startsWith('+') && onlyDigits.length > digits;
    final text = onlyDigits.length <= digits
        ? onlyDigits
        : hasCountryCode
            ? onlyDigits.substring(onlyDigits.length - digits)
            : onlyDigits.substring(0, digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
