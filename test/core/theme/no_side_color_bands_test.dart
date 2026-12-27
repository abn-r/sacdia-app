import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard de `DESIGN-SYSTEM.md` §4.3: ninguna tarjeta lleva una banda de color
/// en un lado. El estado se marca con ícono, pastilla o borde uniforme.
///
/// Una línea puede quedar fuera con `// ds-allow: <motivo>`.

/// Contenido entre paréntesis que empieza en [open] (índice tras el `(`).
String _arguments(String source, int open) {
  var depth = 1;
  var i = open;
  while (depth > 0 && i < source.length) {
    if (source[i] == '(') depth++;
    if (source[i] == ')') depth--;
    i++;
  }
  return source.substring(open, i);
}

final _border = RegExp(r'\bBorder(?:Directional)?\(');
final _side = RegExp(r'\b(?:left|right|start|end):');
final _box = RegExp(r'\b(?:Container|ColoredBox|DecoratedBox|SizedBox)\(');

/// Ancho propio de la caja: la primera propiedad `width`, de 3 a 12 px.
final _bandWidth = RegExp(r'^\s*(?:key:[^,]+,\s*)?width: (?:[3-9]|1[0-2])\b');
final _height = RegExp(r'\bheight:');
final _color = RegExp(r'\bcolor:');

List<String> sideBandsIn(String source) {
  final code = source
      .split('\n')
      .map((l) => l.contains('ds-allow') ? '' : l.split('//').first)
      .join('\n');
  int line(int offset) => '\n'.allMatches(code.substring(0, offset)).length + 1;

  return [
    for (final m in _border.allMatches(code))
      if (_side.hasMatch(_arguments(code, m.end)))
        '${line(m.start)}: borde de un solo lado',
    for (final m in _box.allMatches(code))
      if (_arguments(code, m.end) case final args
          when _bandWidth.hasMatch(args) &&
              _color.hasMatch(args) &&
              !_height.hasMatch(args))
        '${line(m.start)}: barra angosta a todo el alto',
  ];
}

void main() {
  test('detecta el borde lateral y la barra angosta', () {
    expect(
      sideBandsIn('Border(left: BorderSide(color: a, width: 3))'),
      hasLength(1),
    );
    expect(sideBandsIn('Container(width: 4, color: tier)'), hasLength(1));
  });

  test('acepta borde uniforme, separadores y puntos', () {
    expect(sideBandsIn('Border.all(color: a)'), isEmpty);
    expect(sideBandsIn('Border(top: BorderSide(color: a))'), isEmpty);
    expect(sideBandsIn('Container(width: 6, height: 6, color: a)'), isEmpty);
    expect(sideBandsIn('const SizedBox(width: 8)'), isEmpty);
  });

  test('ninguna pantalla usa una banda de color lateral', () {
    final found = <String>[
      for (final file
          in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final band in sideBandsIn(file.readAsStringSync()))
            '${file.path}:$band',
    ];
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
