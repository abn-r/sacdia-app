import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';
import 'package:sacdia_app/features/honors/presentation/views/honors_catalog_view.dart';

import '../../../../support/l10n_test_support.dart';
import '../../../../support/riverpod_test_support.dart';

void main() {
  setUpAll(loadSpanishTranslations);

  Future<void> pumpCatalog(WidgetTester tester) async {
    await tester.pumpWidget(
      testProviderScope(
        overrides: [
          activeHonorCatalogClubTypeIdProvider
              .overrideWithValue(const AsyncValue.data(2)),
          honorCategoriesProvider.overrideWith((ref) async => const []),
          userHonorStatsLocalProvider
              .overrideWithValue(const AsyncValue.data({})),
          honorsWithStatusProvider.overrideWithValue(const AsyncValue.data([])),
        ],
        child: const MaterialApp(home: HonorsCatalogView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('with all categories and no search the text is neutral',
      (tester) async {
    await pumpCatalog(tester);

    expect(find.text('No hay especialidades disponibles'), findsOneWidget);
  });

  testWidgets('a search without matches names the word', (tester) async {
    await pumpCatalog(tester);

    await tester.enterText(find.byType(TextField), 'nudos');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Sin resultados para "nudos"'), findsOneWidget);
  });

  testWidgets('an empty category keeps its own text', (tester) async {
    await pumpCatalog(tester);

    ProviderScope.containerOf(tester.element(find.byType(HonorsCatalogView)))
        .read(selectedCategoryProvider.notifier)
        .state = 3;
    await tester.pumpAndSettle();

    expect(
      find.text('No hay especialidades en esta categoría'),
      findsOneWidget,
    );
  });
}
