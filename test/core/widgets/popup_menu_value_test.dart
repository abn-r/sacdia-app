import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `PopupMenuButton` treats a null result as «cancelled», so a menu typed as
/// `void` never calls `onSelected`: the option closes the menu and does nothing.
void main() {
  test('no popup menu is typed as void', () {
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => RegExp(r'PopupMenu(Button|Item)<(void|Null)>')
            .hasMatch(file.readAsStringSync()))
        .map((file) => file.path)
        .toList();

    expect(offenders, isEmpty);
  });
}
