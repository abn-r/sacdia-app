import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/materials/presentation/widgets/qty_stepper.dart';

import '../../../../support/l10n_test_support.dart';

void main() {
  setUpAll(loadSpanishTranslations);

  Future<List<int>> pump(WidgetTester tester) async {
    final changes = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: QtyStepper(value: 1, max: 60, onChanged: changes.add),
      ),
    ));
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    return changes;
  }

  testWidgets('the number can be typed instead of tapped 45 times',
      (tester) async {
    final changes = await pump(tester);
    await tester.enterText(find.byType(TextField), '45');
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    expect(changes, [45]);
  });

  testWidgets('more than there is says the range and changes nothing',
      (tester) async {
    final changes = await pump(tester);
    await tester.enterText(find.byType(TextField), '61');
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    expect(find.text('Escribe un número de 1 a 60'), findsOneWidget);
    expect(changes, isEmpty);
  });
}
