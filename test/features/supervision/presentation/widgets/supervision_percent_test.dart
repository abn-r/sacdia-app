import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/supervision/presentation/widgets/supervision_format.dart';

void main() {
  test('redondea como el panel web', () {
    expect(supervisionPercent(400 / 6), '67%');
    expect(supervisionPercent(400 / 7), '57%');
    expect(supervisionPercent(0), '0%');
  });

  test('100% solo cuando no falta nada', () {
    expect(supervisionPercent(99.6), '99%');
    expect(supervisionPercent(100), '100%');
    expect(supervisionPercent(120), '100%');
  });
}
