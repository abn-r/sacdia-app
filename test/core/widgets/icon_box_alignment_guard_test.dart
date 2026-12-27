import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A fixed-size box passes tight constraints to its child, so a `HugeIcon`
/// placed directly in it ignores its own `size` and fills the box. The box
/// needs an `alignment` (or a `Center`) to keep the icon at its size.
void main() {
  test('fixed-size containers align the HugeIcon they hold', () {
    final container = RegExp(r'\bContainer\(');
    final directIcon = RegExp(r'child:\s*(const )?HugeIcon');
    final offenders = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      for (final match in container.allMatches(source)) {
        final arguments = _topLevelArguments(source, match.end);
        if (directIcon.hasMatch(arguments) &&
            arguments.contains('width:') &&
            arguments.contains('height:') &&
            !arguments.contains('padding:') &&
            !arguments.contains('alignment:')) {
          final line = '\n'.allMatches(source.substring(0, match.start)).length;
          offenders.add('${file.path}:${line + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}

/// Text of the argument list that starts at [start], without nested contents.
String _topLevelArguments(String source, int start) {
  final buffer = StringBuffer();
  var depth = 0;
  for (var i = start; i < source.length && depth >= 0; i++) {
    final char = source[i];
    if ('([{'.contains(char)) {
      depth++;
    } else if (')]}'.contains(char)) {
      depth--;
    } else if (depth == 0) {
      buffer.write(char);
    }
  }
  return buffer.toString();
}
