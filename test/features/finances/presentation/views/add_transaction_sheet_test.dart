import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sacdia_app/features/finances/domain/entities/finance_category.dart';
import 'package:sacdia_app/features/finances/domain/entities/transaction.dart';
import 'package:sacdia_app/features/finances/presentation/widgets/transaction_month_move_notice.dart';
import 'package:sacdia_app/features/finances/presentation/providers/finances_providers.dart';
import 'package:sacdia_app/features/finances/presentation/views/add_transaction_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../support/riverpod_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> translations;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    await initializeDateFormatting('es');
    translations = jsonDecode(
      await File('assets/translations/es.json').readAsString(),
    ) as Map<String, dynamic>;
  });

  Future<void> pumpSheet(
    WidgetTester tester,
    List<FinanceCategory> categories, {
    FinanceTransaction? existing,
  }) async {
    await tester.pumpWidget(
      testProviderScope(
        overrides: [
          financeCategoriesProvider.overrideWith((ref) async => categories),
        ],
        child: EasyLocalization(
          supportedLocales: const [Locale('es')],
          path: 'assets/translations',
          fallbackLocale: const Locale('es'),
          assetLoader: _TestAssetLoader(translations),
          child: Builder(
            builder: (context) => MaterialApp(
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              locale: context.locale,
              home: Scaffold(body: AddTransactionSheet(existing: existing)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'shows a category icon and only compatible movement categories',
    (tester) async {
      await pumpSheet(tester, const [
        FinanceCategory(id: 1, name: 'Cuotas', typeCode: 0),
        FinanceCategory(id: 2, name: 'Materiales', typeCode: 1),
      ]);

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is HugeIcon && widget.icon == HugeIcons.strokeRoundedTag01,
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Selecciona una categoría'));
      await tester.pumpAndSettle();

      expect(find.text('Cuotas'), findsOneWidget);
      expect(find.text('Materiales'), findsNothing);

      await tester.tap(find.text('Cuotas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Egreso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selecciona una categoría'));
      await tester.pumpAndSettle();

      expect(find.text('Cuotas'), findsNothing);
      expect(find.text('Materiales'), findsOneWidget);
    },
  );

  FinanceTransaction movement(DateTime date) => FinanceTransaction(
        id: 4,
        type: TransactionType.income,
        amount: 50,
        description: 'Cuota',
        date: date,
        year: date.year,
        month: date.month,
        category: const FinanceCategory(id: 1, name: 'Cuotas', typeCode: 0),
        registeredByName: 'Ana',
        registeredAt: date,
      );

  const noticeKey = Key('transaction-month-move-notice');

  testWidgets('creating shows no month-move notice', (tester) async {
    await pumpSheet(tester, const []);

    expect(find.byKey(noticeKey), findsNothing);
  });

  testWidgets('editing without changing the month shows no notice',
      (tester) async {
    await pumpSheet(
      tester,
      const [FinanceCategory(id: 1, name: 'Cuotas', typeCode: 0)],
      existing: movement(DateTime(2026, 11, 3)),
    );

    expect(find.byKey(noticeKey), findsNothing);
  });

  testWidgets('says amounts are whole pesos and rejects cents', (tester) async {
    await pumpSheet(tester, const []);
    expect(find.text('Pesos enteros, sin centavos.'), findsOneWidget);

    final amount = find.byType(TextFormField).first;
    await tester.enterText(amount, '1,250.50');
    // Nothing the user wrote or pasted is dropped behind their back.
    expect(find.text('1,250.50'), findsOneWidget);

    tester.state<FormState>(find.byType(Form)).validate();
    await tester.pumpAndSettle();
    expect(
      find.text('Escribe el monto en pesos enteros, sin centavos.'),
      findsOneWidget,
    );

    await tester.enterText(amount, '1,250');
    tester.state<FormState>(find.byType(Form)).validate();
    await tester.pumpAndSettle();
    expect(
      find.text('Escribe el monto en pesos enteros, sin centavos.'),
      findsNothing,
    );
  });

  group('TransactionMonthMoveNotice', () {
    Future<void> pumpNotice(
      WidgetTester tester,
      DateTime original,
      DateTime selected,
    ) async {
      await tester.pumpWidget(
        testProviderScope(
          child: EasyLocalization(
            supportedLocales: const [Locale('es')],
            path: 'assets/translations',
            fallbackLocale: const Locale('es'),
            assetLoader: _TestAssetLoader(translations),
            child: Builder(
              builder: (context) => MaterialApp(
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
                home: Scaffold(
                  body: TransactionMonthMoveNotice(
                    original: original,
                    selected: selected,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('same month: draws nothing', (tester) async {
      await pumpNotice(tester, DateTime(2026, 11, 3), DateTime(2026, 11, 28));

      expect(find.byKey(noticeKey), findsNothing);
    });

    testWidgets('another month, same year: names both months and the year',
        (tester) async {
      await pumpNotice(tester, DateTime(2026, 11, 3), DateTime(2026, 12, 2));

      expect(
        find.text('Este movimiento pasará de noviembre a diciembre de 2026.'),
        findsOneWidget,
      );
    });

    testWidgets('another year: names both years', (tester) async {
      await pumpNotice(tester, DateTime(2026, 12, 30), DateTime(2027, 1, 2));

      expect(
        find.text(
          'Este movimiento pasará de diciembre de 2026 a enero de 2027.',
        ),
        findsOneWidget,
      );
    });
  });
}

class _TestAssetLoader extends AssetLoader {
  final Map<String, dynamic> translations;

  const _TestAssetLoader(this.translations);

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    return translations;
  }
}
