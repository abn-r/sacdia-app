import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A bottom sheet has no app bar above its scroll: adding the bar inset there
/// leaves an empty gap before the first item.
void main() {
  test('no bottom sheet pads its scroll with the app bar inset', () {
    final classStart = RegExp(r'^class (\w+)');
    final offenders = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))) {
      var current = '';
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        current = classStart.firstMatch(lines[i])?.group(1) ?? current;
        if (current.contains('Sheet') &&
            lines[i].contains('SacTopBar.paddingBelowBar(')) {
          offenders.add('${file.path}:${i + 1} ($current)');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
