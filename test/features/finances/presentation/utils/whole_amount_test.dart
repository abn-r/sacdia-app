import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/finances/presentation/utils/whole_amount.dart';

void main() {
  test('reads whole amounts, with or without thousands separators', () {
    expect(parseWholeAmount('1250'), 1250);
    expect(parseWholeAmount(' 1,250 '), 1250);
    expect(parseWholeAmount('1,234,567'), 1234567);
    expect(parseWholeAmount('1250.00'), 1250);
    expect(parseWholeAmount('1,250.0'), 1250);
  });

  test('rejects cents and ambiguous numbers instead of cutting them', () {
    for (final text in ['1250.50', '1,250.50', '1.250', '12,50', '.', '']) {
      expect(parseWholeAmount(text), isNull, reason: text);
    }
  });
}
