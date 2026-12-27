import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/club_monogram.dart';

void main() {
  test('salta la palabra «Club», que no distingue a nadie', () {
    expect(clubMonogram('Club Panteras'), 'PA');
    expect(clubMonogram('CLUB  aguilas'), 'AG');
    expect(clubMonogram('Clube Orion'), 'OR');
    expect(clubMonogram('Club de Halcones'), 'HA');
  });

  test('usa el nombre tal cual cuando no empieza por «Club»', () {
    expect(clubMonogram('Estrella del Mar'), 'ES');
    expect(clubMonogram('Clubrio'), 'CL');
    expect(clubMonogram('Club'), 'CL');
    expect(clubMonogram('Élite'), 'ÉL');
    expect(clubMonogram('  '), '·');
  });
}
