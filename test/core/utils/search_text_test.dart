import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/search_text.dart';

void main() {
  test('ignores accents and case both ways', () {
    expect(matchesSearch('Lucía Vargas', 'lucia'), isTrue);
    expect(matchesSearch('Lucia Vargas', 'LUCÍA'), isTrue);
    expect(matchesSearch('Pañoleta de Guía', 'panoleta de guia'), isTrue);
    expect(matchesSearch('Nutrição', 'nutricao'), isTrue);
  });

  test('ignores decomposed accents and extra spaces', () {
    expect(matchesSearch('Lucı́a'.replaceAll('ı', 'i'), 'lucia'), isTrue);
    expect(matchesSearch('Ana  María', ' ana maria '), isTrue);
  });

  test('an empty query matches everything and null text only that', () {
    expect(matchesSearch('Nudos', '  '), isTrue);
    expect(matchesSearch(null, ''), isTrue);
    expect(matchesSearch(null, 'nudos'), isFalse);
  });

  test('does not match other text', () {
    expect(matchesSearch('Nudos', 'aves'), isFalse);
  });

  test('sorts accented names next to the plain ones', () {
    final names = ['Zorros', 'Águilas', 'Leones']..sort(compareSearchText);
    expect(names, ['Águilas', 'Leones', 'Zorros']);
  });
}
