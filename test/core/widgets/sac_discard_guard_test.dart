import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/widgets/sac_discard_guard.dart';

import '../../support/l10n_test_support.dart';

void main() {
  setUpAll(loadSpanishTranslations);

  /// Opens a screen with a text field that starts as "Nudos".
  Future<TextEditingController> open(WidgetTester tester) async {
    final controller = TextEditingController(text: 'Nudos');
    addTearDown(controller.dispose);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      home: const Text('lista'),
    ));
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => SacDiscardGuard(
        hasChanges: () => controller.text != 'Nudos',
        fields: controller,
        child: Scaffold(
          appBar: AppBar(),
          body: TextField(controller: controller),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> goBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('leaves at once when nothing changed', (tester) async {
    await open(tester);
    await goBack(tester);
    expect(find.text('lista'), findsOneWidget);
  });

  testWidgets('typing alone is enough to ask, and staying keeps the text',
      (tester) async {
    final controller = await open(tester);
    await tester.enterText(find.byType(TextField), 'Nudos y amarres');
    await tester.pump();
    await goBack(tester);

    expect(find.text('Tienes cambios sin guardar'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(controller.text, 'Nudos y amarres');
  });

  testWidgets('leaves after choosing to lose the changes', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Otro');
    await tester.pump();
    await goBack(tester);
    await tester.tap(find.text('Salir sin guardar'));
    await tester.pumpAndSettle();

    expect(find.text('lista'), findsOneWidget);
  });
}
