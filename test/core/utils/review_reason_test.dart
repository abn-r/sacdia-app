import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/review_reason.dart';

void main() {
  test('bounds match the backend (5 to 500, trimmed)', () {
    expect(kReviewReasonMin, 5);
    expect(kReviewReasonMax, 500);
  });

  test('isValidReviewReason trims and enforces both bounds', () {
    expect(isValidReviewReason(null), isFalse);
    expect(isValidReviewReason(''), isFalse);
    expect(isValidReviewReason('        '), isFalse);
    expect(isValidReviewReason('  abcd  '), isFalse);
    expect(isValidReviewReason('abcde'), isTrue);
    expect(isValidReviewReason('  abcde  '), isTrue);
    expect(isValidReviewReason('a' * 500), isTrue);
    expect(isValidReviewReason('a' * 501), isFalse);
  });
}
